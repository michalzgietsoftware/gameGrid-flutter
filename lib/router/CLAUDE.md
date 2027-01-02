# lib/router/ - route table (URL contract)

**Responsibility:** the go_router configuration: every path of the app, its path parameters and query parameters. Routes only; no screen content and no Supabase access.

## File map

```
routes.dart     - abstract class Routes (path constants: landing, myTeams (S97, `/teams`), myRefereeing (S106, `/referee-assignments`), staffClaim (S109, `/staff/claim`, always open: the fragment token is read by the page), teamManage (S97, `/teams/:teamId/manage`, `teamManagePath(id)`), teamStatistics (S112, `/teams/:teamId/statistics`, `teamStatisticsPath(id)`, the statistics access page), login, register, resetPassword, updatePassword, authCallback, profile, accountDelete (S134, `/account/delete`), dashboard, league, match, publicLeague (S45, `/public/leagues/:leagueId`; `publicLeaguePath(id)`), devGallery, splash, policyVolleyref and policyVolleyrefPl (S67 dev redirect routes), policyGamegrid and policyGamegridPl (S101 dev redirect routes); `leaguePath(id)` builds `/leagues/<id>` with the id encoded; `leagueTabPath(id, tab)` adds `?tab=`; `publicLeagueTabPath(id, PublicLeagueTab)` (S168) does the same for the public page (enum PublicLeagueTab: standings, schedule); `backPathFor(location)` is the one table of back targets (`/leagues/<id>` -> dashboard, else null; AppScaffold's back overlay is shown only for a non-null result); invitation (S62, `/invitations/:token`, the S60 link), invitations (`/invitations`, the result route without a token), `invitationPath(token)`, `withRedirect(path, redirect)` adds `?redirect=` when given; `withClient(path, client)` adds `?client=` (S134); query names tab, redirect, error, client); `landingDeleted(client)` (S134, `/?deleted=1` plus `client`, query key `deletedQuery`); enum LeagueTab (?tab=teams|schedule|standings|members; members is S123, shown to the owner and admins, the page falls back to Teams without it) admin (S143, `/admin`, signed in; the page shows not-found without platformAdmin).
app_router.dart - createRouter({refresh, redirect, enableDevGallery, localeController}): GoRouter with the full route table, /dashboard (DashboardPage, S19), /leagues/:leagueId (LeagueDetailPage, S21, tab from `?tab=`), /splash (SplashPage), /update-password (UpdatePasswordPage), /auth/callback (AuthCallbackPage, S15), NotFoundPage as errorBuilder; /dev/gallery registered only when enableDevGallery is true; /policies/volleyref and /policies/volleyref/pl (`Routes.policyVolleyref`/`policyVolleyrefPl`) build PolicyRedirectPage (dev web server redirect, S67); /policies/gamegrid and /policies/gamegrid/pl (`Routes.policyGamegrid`/`policyGamegridPl`, S101) do the same; RedirectFn typedef
auth_guard.dart - pure functions: authRedirect(status, uri, flags, {recoveryPending}) (the S11 redirect rules: unknown -> /splash, protected -> /login?redirect=, signed-in auth pages -> /dashboard) and safeRedirectPath(raw) (open-redirect check for the redirect value, shared with S12); S134: a signed-in visitor of `/?deleted=1` renders the landing page (not sent to the dashboard); S62: `/invitations*` are protected; S106: `/referee-assignments` is protected, and a signed-in visitor of `/`, `/login` or `/register` goes to the carried `redirect` when it is an in-app path that is not an auth page
```

## Who calls whom

`lib/app.dart` calls `createRouter()` with `refresh: session` and `redirect: authRedirect(session.status, state.uri, flags, ...)`. Route builders create pages in `lib/pages/` (`MatchPage` on `/matches/:matchId` since S43; `LandingPage` on `/`, `SplashPage`, `LoginPage` on `/login`, which reads `redirect` and `error` from the query; `RegisterPage` on `/register`, `ResetPasswordPage` on `/reset-password`, `ProfilePage` on `/profile` with the LocaleController from createRouter); `DeleteAccountPage` on `/account/delete` (S134, `client` from the query); `LandingPage` also reads `deleted` and `client` from the query (S134). The guard reads only the session and the flags, never Supabase.

## Invariants

- Paths keep the legacy shapes (`/matches/:matchId`, `/policies/volleyref/pl`): old shared links and QR codes must keep working. Do not rename a path.
- Every route in the legacy table exists; `/api-test` and `/api/**` are not ported.
- Adding a screen: replace the `PlaceholderPage` builder of its route in `app_router.dart`; do not add a second route for the same path. `Routes.matchPath(id)` builds `/matches/<id>` with the id encoded (S43).
- The policy pages (`/policies/volleyref`, `/policies/volleyref/pl`, and the S101 GameGrid pages `/policies/gamegrid`, `/policies/gamegrid/pl`) are static HTML in `web/policies/` (S67), served by Netlify before the SPA fallback (production). Flutter has dev-only routes for them (`Routes.policyVolleyref`, `Routes.policyVolleyrefPl`, `Routes.policyGamegrid`, `Routes.policyGamegridPl`, with and without trailing slash): on the web `PolicyRedirectPage` does a full-page replace to `/index.html` of the page, so `flutter run` shows them at the same URL; off the web they show NotFoundPage. Do not add a second route for the same path.
- Redirects are UX only; RLS enforces access.
- Protected: `/dashboard`, `/profile`, `/account/delete` (S134), `/leagues/*`. Public: `/`, `/login`, `/register`, `/reset-password`, `/update-password`, `/auth/callback`, `/matches/*`, `/public/*` (S45), `/policies/*`. `/matches/*`, `/public/*`, `/policies/*`, `/dev/gallery` and `/auth/callback` never wait for the session (no redirect at all). The callback waits for the session itself (S15).
- Unknown session status redirects every other path to `/splash?redirect=<requested path>`; the splash resolves with the same rules once the status is known.
- The `redirect` query value is untrusted: read it only through `safeRedirectPath`. The guard builds `redirect` only from the requested in-app path.
- `/dev/gallery` exists only when `enableDevGallery` is true (ENV_NAME=local, decided in `isDevGalleryEnabled` in `lib/app_bootstrap.dart`); otherwise it is a 404.
- Invalid configuration is handled in `lib/app.dart` (the router builder), so it covers every route.

## Where new behaviour goes

New route or path parameter -> `routes.dart` (constant) and `app_router.dart` (builder). A new protected or public path -> the rules in `auth_guard.dart` and its table test. Tests in `test/router/`.

Auth links (S15): web emails land on `/auth/callback` (see `docs/auth-redirect-urls.md`). Mobile gap: the deep link `io.gamegrid.app://auth-callback?...` reaches go_router as `/` (empty path normalised), so a recovery link ends on `/update-password` through the `/` rule (recoveryPending), a sign-up link on `/dashboard`, and a provider error link on `/` without a message. Not mapped to `/auth/callback` (see Backtrack item 12 of the S15 spec).
