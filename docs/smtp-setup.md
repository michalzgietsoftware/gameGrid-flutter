# SMTP and the app email outbox: setup

Status: provider NOT chosen (decision `docs/decisions/0009-transactional-email-provider-open.md`). Every value below that is a provider or secret value is `TODO` until the owner fills it in the hosted project. Nothing in this repository holds a real value. Owner steps are also listed in `hitl-todo.md` (section "Email sending").

## What runs where

- App emails (league invitations, referee assignments, team link requests) are queued in the table `email_outbox` in the same transaction as the business write (`enqueue_email`).
- The Edge Function `email-worker` sends them. pg_cron (`email-worker-tick`, every minute) calls `email_worker_tick()`, which posts to the function through pg_net with the shared secret in the header `x-email-worker-secret`.
- Auth mails (signup, reset, invitation by Auth) keep the Supabase Auth SMTP setting in the dashboard (section 2 below).

## 1. Values the owner sets in the hosted project

| Where | Name | Value | Notes |
|---|---|---|---|
| Vault (SQL, as postgres) | `email_worker_url` | `https://<project-ref>.supabase.co/functions/v1/email-worker` | `<project-ref>` is `TODO` |
| Vault (SQL, as postgres) | `email_worker_secret` | `TODO` (random, at least 32 characters) | Same value as the function secret below |
| Edge Function secrets (`supabase secrets set`) | `EMAIL_WORKER_SECRET` | `TODO` (same as the Vault value) | Unset refuses every call (503) |
| Edge Function secrets | `SITE_URL` | `TODO` (for example `https://<app-domain>`) | Base URL for links in the emails |
| Edge Function secrets | `EMAIL_TRANSPORT` | `smtp` | Default when unset; `inbucket` is for local dev only and must never be set on hosted |
| Edge Function secrets | `SMTP_HOST` | `TODO` | Provider host |
| Edge Function secrets | `SMTP_PORT` | `TODO` (587 with STARTTLS, or 465 for implicit TLS) | |
| Edge Function secrets | `SMTP_USER` | `TODO` | Provider login |
| Edge Function secrets | `SMTP_PASS` | `TODO` | Provider password or API key. Never commit it |
| Edge Function secrets | `CORS_ALLOWED_ORIGINS` | unset, or `TODO` (a comma-separated list of extra origins; leave unset when `SITE_URL` is the only web origin) | S61: `invite-member` answers browsers only for `SITE_URL` and these origins. Never `*` |
| Edge Function secrets | `EMAIL_FROM` | `TODO` (for example `SMYLE-volley <no-reply@mail.<domain>>`) | Sender domain: see section 3 |

Set the secrets with the Supabase CLI or the dashboard (Edge Functions > Secrets). Do not write them into `supabase/config.toml`, `supabase/seed.sql` or any `.env` file in the repository.

The function `invite-member` (S60, CORS S61) reads `SITE_URL` too: it is the only origin the browser may call the function from (see `supabase/functions/invite-member/cors.ts`). Without it the web app's invitations are refused by the browser.

Deploy: `supabase functions deploy email-worker`. `verify_jwt` is off for this function in `supabase/config.toml` (`[functions.email-worker]`), because pg_cron sends no JWT; the shared secret is the only gate.

## 2. Auth mails (signup, reset)

Supabase Auth keeps its own SMTP setting (Dashboard > Authentication > SMTP settings). Use the same provider and the sending subdomain, with:

- Host, port, user, password: `TODO` (the provider's values)
- Sender name `SMYLE-volley`, sender address `TODO`

The default Supabase SMTP is rate limited and for testing only.

## 3. DNS (SPF, DKIM, DMARC) for the sending domain

Use a dedicated subdomain, for example `mail.<domain>` (`TODO`). Records follow `agent_docs/auth-and-email.md`:

1. SPF: TXT on the sending domain, `v=spf1 include:<provider> ~all` (`TODO` provider include).
2. DKIM: the CNAME or TXT keys the provider gives you (`TODO`); verify in the provider console.
3. DMARC: TXT at `_dmarc.<domain>`, `v=DMARC1; p=none; rua=mailto:<dmarc-address TODO>`; move to `quarantine` and then `reject` once the reports are clean.
4. Send a test to a mail-tester address and to a Gmail "show original": SPF, DKIM and DMARC must all `pass`.

## 4. Checks after the first deploy

```sql
-- the two jobs exist
select jobname, schedule, active from cron.job where jobname like 'email%';

-- the last ticks: 200 with {"claimed": n, ...}; 503 means a secret or the transport is not set
select status_code, left(content::text, 200), created
from net._http_response order by id desc limit 5;

-- the outbox: pending, sending, failed, dead and sent counts
select status, count(*) from public.email_outbox group by status;
```

A `dead` row has `last_error` with a short code (`smtp_rcpt_rejected`, `smtp_auth_failed`, `smtp_io_error`, `invalid_recipient`, `invalid_payload:...`). The worker never writes recipient addresses or tokens to logs.

Delivery is at least once. If the worker crashes after the SMTP send but before `complete_email`, the row stays `sending` and is reclaimed after 10 minutes, so the same mail can be sent twice. The idempotency key prevents duplicate rows, not a duplicate send after a crash.

## 4a. Payload retention (S125)

The payload of an outbox row holds data for the mail (for an invitation, the raw invitation token), so it does not stay longer than the retention period:

- The cron job `email-outbox-payload-purge` runs daily at 00:35 UTC and calls `purge_email_outbox_payloads()`.
- The retention period is 30 days, counted from `created_at`. It is the default of the function argument (`p_older_than interval default '30 days'`), defined once in `supabase/migrations/20261215130000_email_outbox_retention.sql`.
- Rows older than that lose their payload. A `pending` or `failed` row also becomes `dead` with `last_error = 'retention_expired'`, so the worker never sends it. Status, recipient and attempt history stay.
- To change the period, add a new migration that replaces the function with another default (never edit the applied one), or call it by hand as postgres for a one-off run: `select public.purge_email_outbox_payloads(interval '14 days');`. Check the job with `select jobname, schedule from cron.job where jobname = 'email-outbox-payload-purge';`.
- The function is not callable by any API role (no PUBLIC, anon, authenticated or service_role execute); run it in the SQL editor as postgres.

## 5. Local development (no account needed)

The local chain uses Mailpit (the `supabase_inbucket_*` container):

1. `supabase start` (the Vault values come from `supabase/seed.sql` and are dev values only; the dev secret is in `supabase/config.toml` under `[edge_runtime.secrets]`).
2. Serve the function with the committed dev values, not with a `.env` file: write a scratch file with `EMAIL_WORKER_SECRET`, `EMAIL_TRANSPORT=inbucket` and `SITE_URL`, then run `supabase functions serve email-worker --env-file <that file> --no-verify-jwt`. `supabase start` does not start the edge runtime in the current CLI version.
3. Enqueue a test row as postgres (`select public.enqueue_email('league_invitation', null, 'you@example.test', '{"leagueName":"Test","role":"viewer","token":"<16+ url-safe characters>"}'::jsonb, 'local-1');`) and open http://127.0.0.1:54324 within about two minutes.

### 5a. Local invitation check (S128)

`mise run check-invite-flow` (`scripts/check_invite_flow.sh`) runs the whole chain against the running local stack: it serves `invite-member` and `email-worker` with a scratch env file (mode 600, under `mktemp -d`, removed on exit), creates an owner and an invitee (`s128-*@example.test`), a league, and asserts 200, 409, 403 and 401 on `invite-member`. Then it calls `email-worker` with the dev secret, reads the link from the mail in Mailpit (the token is never printed), accepts as the invitee and asserts membership and an outbox row `sent` with an empty payload. It refuses any host other than 127.0.0.1 or localhost, purges only its own test data and compares row counts before and after. It is not part of `flutter test` or CI.

### 5b. Why `supabase start` does not start the edge runtime (S128 finding)

Facts, observed on 2026-12-15 with Supabase CLI 3.2.0 (the version on this machine) and this repository's `supabase/config.toml` (`[edge_runtime] enabled = true`, `policy = "per_worker"`, `deno_version = 2`, `[edge_runtime.secrets]` with the dev values):

- `supabase start` (with and without `--debug` and `--experimental`) prints `Stopped services: [supabase_imgproxy_gamegrid supabase_edge_runtime_gamegrid supabase_pooler_gamegrid]`. No container named `supabase_edge_runtime_*` exists afterwards (`docker ps -a`).
- `supabase status` lists no `FUNCTIONS_URL`, so the CLI does not report a functions endpoint.
- `supabase start --help` has `--exclude` (names of containers not to start). This repository passes no `--exclude`, and no exclusion is set in `config.toml`.
- The list in `Stopped services` also names imgproxy and the pooler, which this config does not enable. So the list does not show that the edge runtime was planned. It is only the set of containers that are not running.
- The CLI binary contains the code that adds a `functions` service to the start plan when `edge_runtime.enabled` is true. The config value is therefore read. Why the plan still does not start the container is NOT confirmed.
- `supabase functions serve` runs the functions without a separate edge container: none was left after the check (checked after it stopped; not checked while it ran).
- The local image `public.ecr.aws/supabase/edge-runtime:v1.79.1` is present, while the CLI binary pins `ghcr.io/supabase/cli/edge-runtime:v1.79.1-r0`. Whether that matters is NOT confirmed.
- The CLI ships no docs on disk. A newer CLI (v3.6.0) is available. It was NOT tested; a CLI upgrade is a separate decision.

Decision: no flag or `config.toml` setting was found that makes `supabase start` start the edge runtime in 3.2.0, so `config.toml` is unchanged (changing it would alter CI and the hosted deploy). Use `supabase functions serve` as in section 5 and `scripts/check_invite_flow.sh`. Re-test with a newer CLI before relying on `supabase start` for functions.

## 6. Rotating the secret

1. Set the new value in Vault (`select vault.update_secret(id, '<new>') from vault.secrets where name = 'email_worker_secret';`).
2. Set the same value as `EMAIL_WORKER_SECRET` and redeploy the function (`supabase secrets set`, then `supabase functions deploy email-worker`).
3. Check the next tick returns 200, not 401.

Until step 2 is done, ticks fail with 401 and rows wait; nothing is lost and no attempt is spent (the 401 happens before any claim).
