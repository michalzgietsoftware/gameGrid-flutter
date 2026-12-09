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
| integration | the integration `SITE_URL` (owner TODO) | `<SITE_URL>/auth/callback`, `io.gamegrid.app://auth-callback`, `volleyref://auth-callback` |
| prod | the production `SITE_URL` (owner TODO) | `<SITE_URL>/auth/callback`, `io.gamegrid.app://auth-callback`, `volleyref://auth-callback` |

The Site URL of a hosted project is `<SITE_URL>` of that environment. The mobile scheme is the same
in every environment because the app has one bundle per platform.

Local: `supabase/config.toml` (`[auth] additional_redirect_urls`) already lists the two local
entries, the older `https://127.0.0.1:3000` and `volleyref://auth-callback` (S86). Keep `site_url = "http://127.0.0.1:3000"`.

## Open checks (S53)

- The allow-list matches exact URLs. Every redirect the app sends has no query (the recovery
  signal comes from the session), so the list entries above are the full set. A `?type=recovery`
  suffix is rejected by Supabase and falls back to the Site URL (seen locally, 2026-12-07).
- Send one sign-up and one reset email to a real inbox per environment and check where the link
  lands (`/auth/callback` on web, the app on Android and iOS).
- The mobile scheme is verified only on a device or emulator. The intent filter
  (`android/app/src/main/AndroidManifest.xml`) and the URL type (`ios/Runner/Info.plist`) must keep
  the scheme `io.gamegrid.app` and the host `auth-callback`.
