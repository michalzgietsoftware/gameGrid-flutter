# Auth and email

## Supabase Auth

- Email + password (and later OAuth) through `supabase_flutter`; session persisted by the SDK.
- A signup trigger creates the `profiles` row (migration `create_profile_on_signup_trigger`).
- Local config: `supabase/config.toml` (`[auth]`, `[auth.email]`). Local emails land in Inbucket (Mailpit) at the port from `config.toml`.
- Redirect URLs (site URL, additional redirect URLs) must list the web host and the mobile deep-link scheme; set them in the dashboard for production.

## Custom SMTP (production)

Default Supabase SMTP is rate-limited and for testing only. Configure a provider (Resend, Postmark, SES, Mailgun) in Dashboard -> Authentication -> SMTP, or via `[auth.email.smtp]` in `config.toml` with `env(SMTP_PASS)`. Use a dedicated sending subdomain, e.g. `mail.<domain>`.

## DNS: SPF, DKIM, DMARC

1. SPF: TXT on the sending domain, `v=spf1 include:<provider> ~all` (one SPF record only).
2. DKIM: publish the CNAME/TXT keys the provider gives you; verify in the provider console.
3. DMARC: TXT at `_dmarc.<domain>`, start with `v=DMARC1; p=none; rua=mailto:dmarc@<domain>`, move to `quarantine` then `reject` once reports are clean.
4. Send a test to a mail-tester / Gmail "show original" and confirm SPF, DKIM, DMARC all `pass`.

## Invitations (planned, with `league_members`)

- Owner invites by email -> row in an `invitations` table (league_id, email, role, token hash, expires_at) -> email with a link `https://<app>/invite/<token>`.
- Accepting requires a signed-in user whose verified email matches; a `security definer` RPC consumes the token and inserts into `league_members`.
- Tokens are single use, expire, and only their hash is stored. RLS: only owners list/create invitations for their league.

## Email templates

Customize confirm / reset / invite templates in the dashboard (or `config.toml` `[auth.email.template.*]`); keep copy localized (en, pl).
