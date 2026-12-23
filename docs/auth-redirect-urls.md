# Auth redirect URLs

Supabase only redirects to URLs on its allow-list. Each environment needs the entries below in
**Authentication > URL Configuration** (hosted project, owner step, `docs/cutover-runbook.md` step 4) and in
`supabase/config.toml` for the local stack.

The app builds the targets in `lib/services/supabase/supabase_auth_service.dart`:

| Flow | Web (`kIsWeb`) | Mobile |
|---|---|---|
| Sign-up confirmation | `<SITE_URL>/auth/callback` | `io.gamegrid.app://auth-callback` |
| Password reset | `<SITE_URL>/auth/callback` | `io.gamegrid.app://auth-callback` |
| Referee app (VolleyRef, S76 / S86; decision 0020) | not used by GameGrid; reserved | `volleyref://auth-callback` |

The referee app (VolleyRef) signs in to this project with e-mail and password (decision 0020, S76; section
"Referee app (VolleyRef)" below). Its redirect scheme `volleyref` is listed for every environment below.
Its universal link (`<SITE_URL>/referee/*`, the match QR code)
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

The callback with a client query, `http://127.0.0.1:3000/auth/callback?client=volleyref` (S134), is accepted as is on the local stack (checked 2026-12-22: the recovery mail link and the verify redirect keep the query); the hosted project is not checked yet and needs the same check before the referee flow relies on it.

Local: `supabase/config.toml` (`[auth] additional_redirect_urls`) already lists the local callback, the older
`https://127.0.0.1:3000`, `io.gamegrid.app://auth-callback` and `volleyref://auth-callback` (S86). Keep `site_url = "http://127.0.0.1:3000"`.

## Referee app (VolleyRef, S76)

VolleyRef is a GameGrid client: it calls `signInWithPassword` on this project with the publishable key (decision
0020, contract v1 in `docs/referee-integration-guide.md` section 1a). Account pages (sign-up, reset, delete) are
web pages of GameGrid that the app opens with `?client=volleyref`; no Auth redirect carries the user back by
default, so `volleyref://auth-callback` is a reserved return target and not yet used by a flow.

- **Scheme:** `volleyref` (decided in S86, so no `TODO`). Host `auth-callback`, no query, exact match.
- **Package id:** `io.github.aboshii.referee` is an assumption (`hitl-todo.md`, S86). It is not an Auth value, so it
  does not appear here.
- **No wildcard:** every entry is an exact URL. No `volleyref://*`, no `https://*`, no foreign host.
- **E-mail templates:** unchanged. The confirmation and reset links use `{{ .ConfirmationURL }}`, which serves
  the web `/auth/callback` for both clients; the `client` parameter is carried by the web flow (S134), not by Auth.

### Token lifetime, refresh rotation and rate limits

| Setting | Value (`config.toml`, dashboard) | Reason |
|---|---|---|
| `jwt_expiry` | 3600 s | Kept at the Supabase default. The SDK refreshes the access token silently, so a shorter lifetime adds refresh calls for no visible gain. The cost of 1 h: PostgREST accepts an access token until it expires even after the account is deleted or the session revoked (contract 1a "Deleted account"); contract 1a asks the app to check `getUser` on start and on return to the foreground to close that gap. A shorter value (for example 900 s) is possible but changes that contract text. Owner decision. |
| `enable_refresh_token_rotation` | on | Each refresh issues a new refresh token and invalidates the old one, so a copied refresh token stops working after the next refresh. Needed for a mobile app that keeps the session on the device. |
| `refresh_token_reuse_interval` | 10 s | A phone that loses the network after the server rotated the token, then retries, must not be signed out. Within 10 s the old token is still accepted. Trade-off: a token stolen in that window works once more. Kept small on purpose. |
| `auth.rate_limit.token_refresh` | 150 per 5 min per IP | Venues share one public IP. About 150 refreshes per 5 min per IP leaves room for many referees: a refresh happens about once per hour per device. Lower it only with evidence. |
| `auth.rate_limit.sign_in_sign_ups` | 30 per 5 min per IP | Blocks password guessing from one IP. A venue with many sign-ins at once is the risk; watch the 429 errors (`over_request_rate_limit`) after the first event. |

Local values: `supabase/config.toml` `[auth]` and `[auth.rate_limit]`. Hosted values: the dashboard checklist below.

## Hosted dashboard checklist (S76)

Owner step, after the first production start (`hitl-todo.md`, S76 lines). Check, do not change, if the values match:

- [ ] Authentication > URL Configuration: Site URL and the redirect list of the production table above (no extra entry).
- [ ] Authentication > Sessions (or the JWT and refresh settings page): JWT expiry 3600 s, refresh token rotation on,
  reuse interval 10 s.
- [ ] Authentication > Rate limits: the values of the table above.
- [ ] Authentication > Email templates: the links are `{{ .ConfirmationURL }}` (no `/api/auth/callback`).

The dashboard page names may differ between Supabase releases; check the values, not the labels.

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
