# Auth redirect URLs

Supabase only redirects to URLs on its allow-list. Each environment needs the entries below in
**Authentication > URL Configuration** (hosted project, owner step, `docs/cutover-runbook.md` step 4) and in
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

Three environments exist: `local`, `test` and `prod`. `prod` is decision 0016 (2026-12-09); `test` is decision 0021 (2026-12-23): a separate hosted Supabase project and Netlify site, so the test project has its own allow-list with the `test` row below.

| Environment | Site URL | Redirect URLs |
|---|---|---|
| local | `http://127.0.0.1:3000` | `http://127.0.0.1:3000/auth/callback`, `https://127.0.0.1:3000`, `io.gamegrid.app://auth-callback`, `volleyref://auth-callback` |
| test | `<TEST_SITE_URL>` (the repository variable `TEST_SITE_URL`, `https://<test-site>.netlify.app`) | `<TEST_SITE_URL>/auth/callback`, `https://pr-*--<test-site>.netlify.app/**` (PR previews, which run on the test site), `io.gamegrid.app://auth-callback`, `volleyref://auth-callback` |
| prod | `https://gamegrid-volley.netlify.app` | `https://gamegrid-volley.netlify.app/auth/callback`, `io.gamegrid.app://auth-callback`, `volleyref://auth-callback` |

The mobile scheme is the same in every environment because the app has one bundle per platform. The test row is set in the test project (owner step, `hitl-todo.md` S135); the preview pattern is a wildcard entry, so every PR preview of the test site is allowed. Replace `<test-site>` with the real site name.

**Interim (decision 0021, one shared database):** until the test project exists, the test site uses the production project, so the test row's redirect URLs (`<TEST_SITE_URL>/auth/callback` and the `pr-*` preview pattern) are added to the **production** allow-list as well. The production Site URL stays `https://gamegrid-volley.netlify.app`. Remove the test entries from production when the test project takes over.

Local: `supabase/config.toml` (`[auth] additional_redirect_urls`) already lists the local callback, the older
`https://127.0.0.1:3000`, `io.gamegrid.app://auth-callback` and `volleyref://auth-callback` (S86). Keep `site_url = "http://127.0.0.1:3000"`.

## Production list (S53)

The hosted project holds exactly these entries and nothing else (runbook step 4). Production is a new Supabase
project (decision 0016), so it starts with no legacy entry. Only with the reset fallback of runbook step 2 would the
old Astro callback `<old host>/api/auth/callback` and other old hosts have to be removed.

- Site URL: `https://gamegrid-volley.netlify.app`
- Redirect URLs:
  - `https://gamegrid-volley.netlify.app/auth/callback`
  - `io.gamegrid.app://auth-callback`
  - `volleyref://auth-callback`

No custom domain before v1 (owner, 2026-12-09). When one comes, it adds its own `/auth/callback` entry and becomes
the Site URL; the `netlify.app` entry is removed only after the custom domain works.

Email templates (Authentication > Email Templates): the links use `{{ .ConfirmationURL }}`, or `{{ .SiteURL }}` plus
`/auth/callback`. The legacy text `{{ .SiteURL }}/api/auth/callback?type=signup` and `?type=recovery` must not be
in a template. Check the rendered link of one sign-up and one reset email (runbook steps 5 and 13).

## Open checks (S53)

- The allow-list matches exact URLs. Every redirect the app sends has no query (the recovery
  signal comes from the session), so the list entries above are the full set. A `?type=recovery`
  suffix is rejected by Supabase and falls back to the Site URL (seen locally, 2026-12-07).
- Send one sign-up and one reset email to a real inbox on production and check where the link
  lands (`/auth/callback` on web, the app on Android and iOS). Owner step: runbook step 13.
- The mobile scheme is verified only on a device or emulator. The intent filter
  (`android/app/src/main/AndroidManifest.xml`) and the URL type (`ios/Runner/Info.plist`) must keep
  the scheme `io.gamegrid.app` and the host `auth-callback`.
