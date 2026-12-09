# Auth redirect URLs

Supabase only redirects to URLs on its allow-list. Each environment needs the entries below in
**Authentication > URL Configuration** (hosted projects, owner step, verified in S53) and in
`supabase/config.toml` for the local stack.

The app builds the targets in `lib/services/supabase/supabase_auth_service.dart`:

| Flow | Web (`kIsWeb`) | Mobile |
|---|---|---|
| Sign-up confirmation | `<SITE_URL>/auth/callback` | `io.gamegrid.app://auth-callback` |
| Password reset | `<SITE_URL>/auth/callback` | `io.gamegrid.app://auth-callback` |
| Referee app sign-in (S86, VolleyRef) | not used by GameGrid; reserved | `volleyref://auth-callback` |

The referee app (VolleyRef) signs in with the same Supabase Auth users (decision 0010). Its redirect scheme
`volleyref` is listed for every environment below. Its universal link (`<SITE_URL>/referee/*`, the match QR code)
is a web page, not an auth redirect target, so it has no entry here; the association files are in `web/.well-known/`.

`<SITE_URL>` is the `SITE_URL` define of the environment (see `agent_docs/environment-setup.md`).

## Entries per environment

| Environment | Site URL | Redirect URLs to add |
|---|---|---|
| local | `http://127.0.0.1:3000` | `http://127.0.0.1:3000/auth/callback`, `io.gamegrid.app://auth-callback`, `volleyref://auth-callback` |
| staging (cutover rehearsal, S53) | the staging `SITE_URL` (`<STAGING_SITE_URL>`, owner TODO) | `<STAGING_SITE_URL>/auth/callback`, `io.gamegrid.app://auth-callback`, `volleyref://auth-callback` |
| integration | the integration `SITE_URL` (owner TODO) | `<SITE_URL>/auth/callback`, `io.gamegrid.app://auth-callback`, `volleyref://auth-callback` |
| prod | the production `SITE_URL` (owner TODO) | `<SITE_URL>/auth/callback`, `io.gamegrid.app://auth-callback`, `volleyref://auth-callback` |

Staging may use the integration project or the production project (owner decision, S53 open questions). If it
uses the production project, its staging origin is added to the production list as an extra entry; it is never a
replacement for the production entries.

The Site URL of a hosted project is `<SITE_URL>` of that environment. The mobile scheme is the same
in every environment because the app has one bundle per platform.

Local: `supabase/config.toml` (`[auth] additional_redirect_urls`) already lists the local callback, the older
`https://127.0.0.1:3000`, `io.gamegrid.app://auth-callback` and `volleyref://auth-callback` (S86). Keep `site_url = "http://127.0.0.1:3000"`.

## Final list for the cutover (S53)

The list that must be in place on the hosted project before the DNS switch. Nothing else is needed for the
Flutter build; the referee app's universal link is not an auth target.

Production (`<SITE_URL>` = the production `SITE_URL`):

- Site URL: `<SITE_URL>`. If the production hostname is the one the Astro site uses today, the Site URL does not
  change at the switch (only the DNS record does, see `docs/cutover-runbook.md` step 17).
- Redirect URLs:
  - `<SITE_URL>/auth/callback`
  - `io.gamegrid.app://auth-callback`
  - `volleyref://auth-callback`
- Legacy: `<SITE_URL>/api/auth/callback` (the Astro callback, see the old `docs/legacy/ops/SUPABASE_CONFIGURATION.md`).
  Keep it while it exists in the list. Remove it only after the Astro site is retired (30 days after the switch,
  `docs/cutover-runbook.md` step 22), as a separate owner step.

Staging (`<STAGING_SITE_URL>`): the same three entries with the staging origin.

Local: `http://127.0.0.1:3000/auth/callback`, `https://127.0.0.1:3000`, `io.gamegrid.app://auth-callback`,
`volleyref://auth-callback` (already in `supabase/config.toml`).

**Rule (S53): nothing is removed from the allow-list before the DNS switch.** Entries are only added before the
switch. A rollback to the Astro site keeps every entry, so the Astro callback keeps working. Removal happens
only after retirement, as described above.

Email templates (Authentication > Email Templates): the links use `{{ .ConfirmationURL }}`, or `{{ .SiteURL }}` plus
`/auth/callback`. The legacy text `{{ .SiteURL }}/api/auth/callback?type=signup` and `?type=recovery` must not remain
in a template after the switch. Check the rendered link of one sign-up and one reset email (cutover runbook step 3).

## Open checks (S53)

- The allow-list matches exact URLs. Every redirect the app sends has no query (the recovery
  signal comes from the session), so the list entries above are the full set. A `?type=recovery`
  suffix is rejected by Supabase and falls back to the Site URL (seen locally, 2026-12-07).
- Send one sign-up and one reset email to a real inbox per environment and check where the link
  lands (`/auth/callback` on web, the app on Android and iOS). Owner steps: runbook steps 2 and 3.
- The mobile scheme is verified only on a device or emulator. The intent filter
  (`android/app/src/main/AndroidManifest.xml`) and the URL type (`ios/Runner/Info.plist`) must keep
  the scheme `io.gamegrid.app` and the host `auth-callback`.
