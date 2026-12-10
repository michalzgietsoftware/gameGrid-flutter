# S104 Transactional email: outbox queue and worker

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S104

**Depends on:** `2026-12-06_1320-cutover-deploy-and-rollback.md`

## TLDR

Backend. GameGrid needs app emails beyond Supabase Auth (league invitations S60, referee assignment notices S106, team link requests S98). Supabase sends only Auth emails through its SMTP setting and has no app-level mail queue. This spec adds a transactional outbox: a table `email_outbox` filled inside the same transaction as the business write (`enqueue_email`), and an Edge Function `email-worker` started every minute by `pg_cron` + `pg_net`. The worker claims a batch with `for update skip locked`, renders the per-template EN/PL text, sends through the `EmailTransport` interface (Inbucket in dev, SMTP/provider in production, provider still undecided: decision 0009), and retries with backoff. Idempotency keys, rate limits and retention are built in. S60 is narrowed to "create the invitation and enqueue the email".

## Goal

One reliable, testable path for every app email: no email lost when the provider is down, none sent twice, none sent from client code.

## Non-goals

- No provider choice (decision 0009 stays open; `SmtpTransport` fails closed while secrets are `TODO`).
- No marketing or digest emails, no per-user notification preferences UI (Backlog).
- No change to Supabase Auth emails (signup, reset), which keep the Auth SMTP setting.

## Legacy behaviour reference

NEW. Existing patterns: `supabase/functions/transition-league-status` (Edge Function), `20260101000300_cron.sql` (pg_cron).

## Design notes

| Option | Verdict |
|---|---|
| Send directly from each Edge Function (S60 as drafted) | Rejected: a provider outage loses mail, no retry, every function repeats the transport code. |
| Supabase Queues (`pgmq` extension) | Possible, but adds an extension, its own API and visibility timeouts that pgTAP covers poorly. Not needed at this volume. |
| **Own table + worker (transactional outbox)** | Recommended: the email row commits or rolls back with the business write, status is queryable, idempotency is a unique index. |

```
email_outbox(
  id uuid pk default gen_random_uuid(),
  idempotency_key text not null unique,          -- e.g. 'referee_assignment:<id>:requested'
  template text not null check (template in ('league_invitation','referee_assignment_requested',
    'referee_assignment_cancelled','referee_assignment_declined','team_link_requested','result_awaiting_approval')),
  locale text not null check (locale in ('en','pl')),
  to_user_id uuid null references auth.users(id) on delete set null,
  to_email text not null,
  payload jsonb not null default '{}' check (pg_column_size(payload) <= 8192),
  status text not null default 'pending' check (status in ('pending','sending','sent','failed','dead')),
  attempts smallint not null default 0,
  next_attempt_at timestamptz not null default now(),
  locked_at timestamptz null,
  last_error text null,                            -- provider message, truncated to 500 chars, no recipient data
  created_at timestamptz not null default now(),
  sent_at timestamptz null
)
index on (status, next_attempt_at)
```

- RLS on, no policy, no client privilege. Only `security definer` functions and the worker (service role, server side) touch it.
- `enqueue_email(p_template, p_to_user_id, p_to_email, p_payload, p_idempotency_key)`: `security definer`, `set search_path = ''`, execute revoked from `public`, `anon`, `authenticated` (callable from other definer functions and the service role only). Resolves the email from `auth.users` when only the user id is given and the locale from `profiles.preferred_locale` (new column, `check in ('en','pl')`, null means the app default). `on conflict (idempotency_key) do nothing` (calling twice is safe).
- Worker `supabase/functions/email-worker`: called by `pg_cron` every minute through `net.http_post` with a shared secret header (`EMAIL_WORKER_SECRET` from Vault; the function refuses other callers). It calls `claim_email_batch(p_limit int)` (service role only: rows `pending` or `failed` with `next_attempt_at <= now()`, plus `sending` rows whose `locked_at` is older than 10 minutes; `for update skip locked`; sets `sending`, `locked_at`, `attempts + 1`), renders, sends, then `complete_email(id, ok, error)`.
- Secrets in links: a payload may carry a raw token (invitation, claim link). `complete_email(ok = true)` replaces `payload` with `{}` so no usable link stays in the table after sending; `dead` rows get the same treatment.
- Retries: backoff 1 min, 5 min, 30 min, 2 h, 12 h; after 5 failed attempts `dead`. A permanent provider rejection (invalid address) goes to `dead` at once.
- Rate limits: global `app_config_int('email_max_per_minute', 30)` per worker run (S91 table; fallback 30 if S91 is not merged: the function default); per recipient max 10 per hour (rows over the cap get `next_attempt_at` moved to the next hour, not dropped).
- Templates: `supabase/functions/email-worker/templates/<template>.ts`, each exporting `{subject, text, html}` for `en` and `pl`; payload keys are validated per template; links use `SITE_URL` from the function env. No user-typed free text is put into HTML without escaping.
- Retention (cron, daily): `sent` rows older than 30 days are deleted; `dead` rows older than 90 days are deleted. `to_email` and `payload` are personal data (S90 section 8).
- Local and CI: transport `inbucket` (default), so the whole chain runs against `supabase start` with no account; the cron job calls the local functions URL.
- The `EmailTransport` interface, `InbucketTransport` and `SmtpTransport` move here from S60.
- `profiles.preferred_locale` is written by the app when the signed-in user changes language (one call in `LocaleController`).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_email_outbox.sql` | create | table, `profiles.preferred_locale`, `enqueue_email`, `claim_email_batch`, `complete_email`, cron jobs (worker every minute, retention daily), extension `pg_net` if missing |
| `supabase/functions/email-worker/index.ts` | create | worker |
| `supabase/functions/email-worker/email_transport.ts`, `inbucket_transport.ts`, `smtp_transport.ts` | create | transport (moved from S60) |
| `supabase/functions/email-worker/templates/*.ts` | create | EN/PL templates |
| `supabase/functions/email-worker/index.test.ts` | create | Deno tests with a fake transport |
| `supabase/tests/email_outbox.test.sql` | create | pgTAP |
| `lib/controllers/locale_controller.dart`, `lib/services/auth_service.dart` (or a small profile service) | change | write `preferred_locale` when signed in |
| `docs/smtp-setup.md` | create | provider placeholders `TODO`, SPF/DKIM/DMARC checklist link to `agent_docs/auth-and-email.md` |
| `agent_docs/auth-and-email.md`, `supabase/CLAUDE.md` | change | outbox section, file map |

## Service API

```dart
// Existing locale persistence gains one call; no new Flutter service for email.
Future<Result<void>> setPreferredLocale(String languageCode); // 'en' | 'pl'
```

## Controller API

`LocaleController.setLocale` also calls `setPreferredLocale` when a session exists (errors ignored, logged).

## l10n keys

None in the ARB files. Email texts live in the worker templates (EN and PL), reviewed like ARB strings.

## Acceptance criteria

- [ ] `enqueue_email` cannot be executed by `anon` or `authenticated`; clients cannot read `email_outbox` (pgTAP).
- [ ] Enqueue inside a transaction that rolls back leaves no row; the same idempotency key twice gives one row.
- [ ] Two concurrent `claim_email_batch` calls never return the same row.
- [ ] A transport failure moves the row to `failed` with the next backoff; the sixth failure is `dead`; a stale `sending` row is reclaimed after 10 minutes.
- [ ] Global and per-recipient caps defer rows, never drop them.
- [ ] Every template renders in EN and PL with all payload keys; a missing key fails the Deno test.
- [ ] Local: an enqueued `league_invitation` appears in Inbucket within about 2 minutes of `supabase start` with no external account.
- [ ] `SmtpTransport` fails closed while secrets are `TODO`; the worker logs neither tokens nor recipient addresses.
- [ ] Retention job deletes old `sent` and `dead` rows.

## Tests to write

- `supabase/tests/email_outbox.test.sql`
- `supabase/functions/email-worker/index.test.ts`
- `test/controllers/locale_controller_test.dart` (extend)

## Open questions

- Production provider and sender domain: still decision 0009 (Backlog). Not blocking: dev and CI use Inbucket.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db`, Deno tests and `flutter test` green
- [ ] `supabase/CLAUDE.md` and `agent_docs/auth-and-email.md` updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
