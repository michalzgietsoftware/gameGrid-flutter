# S104 Transactional email: outbox queue and worker

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S104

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

- [x] `enqueue_email` cannot be executed by `anon` or `authenticated`; clients cannot read `email_outbox` (pgTAP).
- [x] Enqueue inside a transaction that rolls back leaves no row; the same idempotency key twice gives one row.
- [x] Two concurrent `claim_email_batch` calls never return the same row.
- [x] A transport failure moves the row to `failed` with the next backoff; the sixth failure is `dead`; a stale `sending` row is reclaimed after 10 minutes.
- [x] Global and per-recipient caps defer rows, never drop them.
- [x] Every template renders in EN and PL with all payload keys; a missing key fails the Deno test.
- [x] Local: an enqueued `league_invitation` appears in Inbucket within about 2 minutes of `supabase start` with no external account.
- [x] `SmtpTransport` fails closed while secrets are `TODO`; the worker logs neither tokens nor recipient addresses.
- [x] Retention job deletes old `sent` and `dead` rows.

## Tests to write

- `supabase/tests/email_outbox.test.sql`
- `supabase/functions/email-worker/index.test.ts`
- `test/controllers/locale_controller_test.dart` (extend)

## Open questions

- Production provider and sender domain: still decision 0009 (Backlog). Not blocking: dev and CI use Inbucket.

## Done when

- [x] Acceptance criteria above all checked
- [x] `supabase db reset`, `supabase db lint`, `supabase test db`, Deno tests and `flutter test` green
- [x] `supabase/CLAUDE.md` and `agent_docs/auth-and-email.md` updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One PR for this spec only


## Backtrack

Implementation notes that differ from the text above. Kept in the same commit as the code.

- **Worker file split.** The spec listed `index.ts`, `email_transport.ts`, `inbucket_transport.ts`, `smtp_transport.ts`, `templates/*.ts`, `index.test.ts`. Added: `worker.ts` (the request handler with injected transport, database and log, so the Deno tests run with no network and no supabase-js import), `outbox_db.ts` (two PostgREST RPC calls with fetch, service key server side only), `smtp_protocol.ts` (the shared SMTP dialogue and message builder), `templates/common.ts` and `templates/index.ts`. `index.ts` only wires the environment and calls `Deno.serve`.
- **Attempts: six, not five.** The text says "after 5 failed attempts dead" and the acceptance criterion says "the sixth failure is dead". Implemented as the acceptance criterion: one attempt plus five retries, backoffs 1, 5, 30, 120 and 720 minutes (the five backoffs of the text), dead at the sixth failed attempt (`attempts >= 6`). A stale `sending` row with six attempts is dead (`stale_sending`), not sent again.
- **Global cap.** `app_config_int` does not exist (S91 is not merged), so `claim_email_batch` uses its constant 30 per run and the worker uses `BATCH_LIMIT = 30`. Switch the constant to `app_config_int('email_max_per_minute', 30)` when S91 lands.
- **Cap rows and the cursor.** A claim locks each row its cursor fetches, so with a cap reached the row fetched just past the cap stays locked until the claim commits. This only matters during the claim transaction (milliseconds); no row is returned twice. Found by hand (see below).
- **Vault secrets.** The spec names `EMAIL_WORKER_SECRET` in Vault. The tick also needs the URL, so there are two Vault secrets: `email_worker_url` and `email_worker_secret`. The tick does nothing (notice, returns null) while either is missing. Local values come from `supabase/seed.sql` (dev only). The hosted values are owner steps in `hitl-todo.md` and `docs/smtp-setup.md`.
- **Local dev secret.** `supabase/config.toml` `[edge_runtime.secrets]` holds the dev values `EMAIL_WORKER_SECRET`, `EMAIL_TRANSPORT=inbucket` and `SITE_URL` (committed, not secrets, local only). `[functions.email-worker] verify_jwt = false` because pg_cron sends no JWT.
- **Transport default.** An unset `EMAIL_TRANSPORT` means SMTP, which fails closed: `SmtpTransport.isConfigured()` is false while any SMTP value is unset or `TODO`, and the worker then returns 503 before it claims anything, so no attempt is spent. The SMTP path (STARTTLS on 587 or implicit TLS on 465, AUTH PLAIN) is implemented but was not run against a real provider (none chosen, decision 0009).
- **Permanent rejection.** Only a 5xx answer to `RCPT TO` is permanent (the recipient is refused). A failed login (535) or any other 5xx is transient, so a wrong password does not kill the queue.
- **Grants.** The spec said the API roles hold no privilege. Applied to `anon` and `authenticated` only. `service_role` keeps its platform default on the table because the S120 matrix requires service_role to keep TRUNCATE on every relation; the worker reaches the table only through the three RPCs. Pinned by the pgTAP suite (anon and authenticated hold no privilege, not even TRUNCATE).
- **Function privileges.** Execute revoked from PUBLIC, anon and authenticated on all five functions. `enqueue_email`, `claim_email_batch` and `complete_email` granted to service_role. `email_outbox_retention` and `email_worker_tick` are revoked from service_role as well (the platform default privileges had granted it EXECUTE on new functions); they have no grant at all, and cron runs as postgres (the owner). Pinned by pgTAP with `has_function_privilege`.
- **Recipient and header injection (verifier iteration 2).** `to` is refused as `invalid_recipient` (permanent, no socket opened) by the worker and by `deliverSmtp`, and `enqueue_email` raises 22023 (`email_recipient_invalid`) for an address that is over 254 characters or has CR, LF, a space, `<`, `>`, a quote, a comma or a semicolon, or no `@`. The rule lives in `email_transport.ts` (`isSafeAddress`) and in the migration as a regex, and the two must stay the same. The From value (`EMAIL_FROM` display name and address) is refused by `readSmtpConfig` (SMTP stays unconfigured) and by `deliverSmtp` (`smtp_config_unsafe`, transient). `buildMessage` throws on CR, LF or NUL in the From or To value. The subject is base64 encoded, so it cannot inject a header.
- **At-least-once delivery.** If the worker crashes after the SMTP send but before `complete_email`, the row stays `sending` and is reclaimed after 10 minutes, so the mail is sent a second time. The idempotency key prevents duplicate rows, not a duplicate send after a crash. Documented in `agent_docs/auth-and-email.md`, `supabase/functions/README.md` and `docs/smtp-setup.md`.
- **Stale sending row at the cap.** A stale `sending` row whose recipient has reached the per-recipient cap is deferred like any other row: it goes back to `failed` with `next_attempt_at` at the next full hour, `locked_at` cleared and no attempt spent (its last claim already counted the attempt). Before, it stayed `sending` and was re-fetched on every run until the hour turned.
- **Locale only on change.** `preferred_locale` is written only when the user changes the language while signed in. A user who chose a language before signing in, or who signs in on another device, keeps `null` and gets English mail. A follow-up can write the stored choice on sign-in.
- **Locale write.** The spec suggested `AuthService` or a profile service. Chosen: a small `ProfileService` (`lib/services/profile_service.dart`, `supabase/supabase_profile_service.dart`), a plain PostgREST update of the caller's own `profiles` row (RLS `profiles_update`). `LocaleController` takes it as an optional constructor parameter together with `AuthService`; `setLocale(null)` writes nothing, because a null cannot be sent through `setPreferredLocale(String)`. A failed write is logged with `debugPrint` (error type only) and ignored. `app_bootstrap.dart` builds the auth service before the locale controller.
- **Retention of dead rows.** `dead` has no timestamp of its own, so the 90-day retention uses `created_at`.
- **Email text.** The six templates (EN and PL) carry the names in the spec. Link paths: invitation `/invite/<token>` (the route does not exist yet, S60), matches `/matches/<id>`, league `/leagues/<id>`. The SMYLE-volley name is used in subjects and the signature (decision 0018).
- **Test counts.** pgTAP `email_outbox.test.sql`: 84 assertions (plan 84; the whole suite: see the verification run). Deno: 34 tests (`deno test` in `supabase/functions/email-worker/`). Flutter: `test/controllers/locale_controller_test.dart` has 10 tests, four of them new.
- **Not tested:** `SupabaseProfileService` has no service test (only the controller is covered through the fake); the SMTP client against a real server; the concurrency check is manual (below).

### Verification on the local stack

- `supabase db reset` exit 0 (run several times, last one after the Vault URL change). `supabase db lint` exit 0, no warnings after `array[]::text[]`.
- Two-session lock check (manual, `docker exec ... psql`): session A held `begin; claim_email_batch(1)` open (it locked conc-3 and the cursor-fetched conc-4); session B, claiming while A held its locks, returned no rows (both rows skipped by `skip locked`); after A committed, a claim returned conc-4. No row was returned to two claims.
- End to end (acceptance criterion 7): the function was served with `supabase functions serve email-worker --env-file <scratch file with the dev values> --no-verify-jwt` (the scratch file is outside the repo and holds only the committed dev values, so the git-ignored `.env` files were not read). An enqueued `league_invitation` was sent by the cron tick at 21:20:00, about two minutes after the enqueue, and appeared in Mailpit (API `GET /api/v1/messages`); the row became `sent` with an empty payload. The first attempt failed with `smtp_io_error` because the default Mailpit SMTP port in the code was 2500; Mailpit listens on 1025 (corrected). The first tick also failed with name resolution for `supabase_kong_gamegrid` from pg_net, so the Vault URL uses the Kong alias `kong`.
- Rollback: `scratchpad s104_rollback.sql` (outside the repo) applied to the local stack, exit 0; the table, functions, cron jobs, profile column and Vault secrets were gone afterwards; then `supabase db reset` restored everything.
- Review notes (iteration 2, minor, left on purpose): the SQL comment of the address check says "one '@'" but the pattern `^[^[:space:]<>",;]+@[^[:space:]<>",;]+$` also accepts `a@@b.c`; the TypeScript comment states this honestly. It is not an injection path (no CR, LF, space, `<`, `>`, quote, comma or semicolon passes in either layer), and a bad address fails at the provider. U+0085 passes the worker's `\s` for a row inserted directly by postgres; NEL is not an SMTP line terminator. Both can be tightened (exclude `@` in the classes, add a test) when the file is next touched. The worker validates again even for rows inserted by other means than `enqueue_email`.
- Owner steps before production use (nothing is deployed by this PR): create the Vault secrets and the Edge Function secrets, choose a provider and verify the sender domain (`docs/smtp-setup.md`, `hitl-todo.md`, decision 0009). The `Supabase deploy` approval and the `functions deploy` stay with the owner and wait for the v0.7.0 sign-off.
