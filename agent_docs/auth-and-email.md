# Auth and email

## Supabase Auth

- Email + password (and later OAuth) through `supabase_flutter`; session persisted by the SDK.
- A signup trigger creates the `profiles` row (migration `create_profile_on_signup_trigger`).
- Local config: `supabase/config.toml` (`[auth]`, `[auth.email]`). Local emails land in Mailpit (the container is still named `supabase_inbucket_*`), UI at http://127.0.0.1:54324. `enable_confirmations = true` locally (as in production): a new account gets a verification mail and cannot sign in before clicking it. With `false` Supabase signs the user in at once and sends no mail. After changing `config.toml` restart the stack (`mise run db-stop && mise run db-start`).
- Redirect URLs (site URL, additional redirect URLs) must list the web host and the mobile deep-link scheme; set them in the dashboard for production.
  The list per environment, and the mobile deep link `io.gamegrid.app://auth-callback`, are in `docs/auth-redirect-urls.md` (S15). The redirects carry no query: Supabase matches the allow-list exactly.

## Custom SMTP (production)

The provider and sender domain are NOT decided yet (Backlog item "Transactional email provider and domain (SPF/DKIM/DMARC)", decision `docs/decisions/0009-transactional-email-provider-open.md`). Invitation emails (S60) go through an `EmailTransport` interface with a dev implementation on local Inbucket, so development is not blocked. SMTP values stay `TODO` until the owner decides.

Default Supabase SMTP is rate-limited and for testing only. Configure a provider (Resend, Postmark, SES, Mailgun) in Dashboard -> Authentication -> SMTP, or via `[auth.email.smtp]` in `config.toml` with `env(SMTP_PASS)`. Use a dedicated sending subdomain, e.g. `mail.<domain>`.

## DNS: SPF, DKIM, DMARC

1. SPF: TXT on the sending domain, `v=spf1 include:<provider> ~all` (one SPF record only).
2. DKIM: publish the CNAME/TXT keys the provider gives you; verify in the provider console.
3. DMARC: TXT at `_dmarc.<domain>`, start with `v=DMARC1; p=none; rua=mailto:dmarc@<domain>`, move to `quarantine` then `reject` once reports are clean.
4. Send a test to a mail-tester / Gmail "show original" and confirm SPF, DKIM, DMARC all `pass`.

## Invitations (planned, with `league_members`)

- Owner invites by email -> row in an `invitations` table (league_id, email, role, token hash, expires_at) -> email with a link `https://<app>/invitations/<token>`.
- Accepting requires a signed-in user whose verified email matches; a `security definer` RPC consumes the token and inserts into `league_members`.
- Tokens are single use, expire, and only their hash is stored. RLS: only owners list/create invitations for their league.

## Referee app sign-in

Decision 0020 (2026-12-17, `docs/decisions/0020-smyle-identity-provider.md`, supersedes 0010): this project is the SMYLE identity provider. The referee app signs in directly with e-mail and password and sends users to the web app for sign-up, password reset and account deletion with `?client=volleyref` (contract v1: `docs/referee-integration-guide.md` section 1a; web side S134). Firebase stays in the referee app only for live shares and is no identity. Products with their own Supabase project (athleticRangers) will federate through the Supabase OAuth 2.1 / OIDC server later; it stays disabled until then. The production `SUPABASE_URL` is a custom subdomain (owner BLOCKER in `hitl-todo.md`).

## App email outbox (S104)

App emails other than Auth mails (league invitations, referee assignments, team link requests) are queued in `email_outbox` inside the business transaction with `enqueue_email(template, user_id, email, payload, idempotency_key)` (service role or another security definer function). The Edge Function `email-worker` is ticked every minute by pg_cron through pg_net (`email_worker_tick()`), claims a batch (`claim_email_batch`), renders the EN or PL template, sends through the `EmailTransport` (`inbucket` locally, `smtp` in production) and reports back (`complete_email`). Retries: 1, 5, 30, 120 and 720 minutes; dead at the sixth failed attempt or at a permanent rejection. Sent and dead rows lose their payload; retention deletes sent rows after 30 days and dead rows after 90 days. Recipient addresses are checked by one rule in `enqueue_email` (22023) and again in the worker (`invalid_recipient`, permanent): no CR, LF, space, `<`, `>`, quote, comma or semicolon, and at most 254 characters. Delivery is at least once: if the worker crashes after the SMTP send but before `complete_email`, the row stays `sending` and is reclaimed after 10 minutes, so that mail is sent a second time. The idempotency key prevents duplicate rows, not a duplicate send after a crash. Details and the owner steps: `docs/smtp-setup.md`, spec `specification/2026-12-06_1350a-email-outbox-queue.md`.

Local: `supabase start` (the Vault values come from `supabase/seed.sql`, the dev secret from `supabase/config.toml` `[edge_runtime.secrets]`), then `supabase functions serve email-worker --env-file <file with the dev values>` (this CLI version does not start the edge runtime with `supabase start`). Mail lands in Mailpit at http://127.0.0.1:54324 within about two minutes of an enqueue.

## Email templates

Customize confirm / reset / invite templates in the dashboard (or `config.toml` `[auth.email.template.*]`); keep copy localized (en, pl).
