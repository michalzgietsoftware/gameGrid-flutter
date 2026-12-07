# lib/router/ - route table (URL contract)

**Responsibility:** the go_router configuration: every path of the app, its path parameters and query parameters. Routes only; no screen content and no Supabase access.

## File map

```
routes.dart     - abstract class Routes (path constants: landing, login, register, resetPassword, updatePassword, profile, dashboard, league, match, policyVolleyref, policyVolleyrefPl, devGallery, splash; query names tab, redirect, error); enum LeagueTab (?tab=teams|schedule|standings)
app_router.dart - createRouter({refresh, redirect, enableDevGallery, localeController}): GoRouter with the full route table, /splash (SplashPage), NotFoundPage as errorBuilder; /dev/gallery registered only when enableDevGallery is true; RedirectFn typedef
auth_guard.dart - pure functions: authRedirect(status, uri, flags, {recoveryPending}) (the S11 redirect rules: unknown -> /splash, protected -> /login?redirect=, signed-in auth pages -> /dashboard) and safeRedirectPath(raw) (open-redirect check for the redirect value, shared with S12)
```

## Who calls whom

`lib/app.dart` calls `createRouter()` with `refresh: session` and `redirect: authRedirect(session.status, state.uri, flags, ...)`. Route builders create pages in `lib/pages/` (currently `PlaceholderPage`, `HomePage`, `SplashPage`, `LoginPage` on `/login`, which reads `redirect` and `error` from the query; `RegisterPage` on `/register`, `ResetPasswordPage` on `/reset-password`). The guard reads only the session and the flags, never Supabase.

## Invariants

- Paths keep the legacy shapes (`/matches/:matchId`, `/policies/volleyref/pl`): old shared links and QR codes must keep working. Do not rename a path.
- Every route in the legacy table exists; `/api-test` and `/api/**` are not ported.
- Adding a screen: replace the `PlaceholderPage` builder of its route in `app_router.dart`; do not add a second route for the same path.
- Redirects are UX only; RLS enforces access.
- Protected: `/dashboard`, `/profile`, `/leagues/*`. Public: `/`, `/login`, `/register`, `/reset-password`, `/update-password`, `/matches/*`, `/policies/*`. `/matches/*`, `/policies/*` and `/dev/gallery` never wait for the session (no redirect at all).
- Unknown session status redirects every other path to `/splash?redirect=<requested path>`; the splash resolves with the same rules once the status is known.
- The `redirect` query value is untrusted: read it only through `safeRedirectPath`. The guard builds `redirect` only from the requested in-app path.
- `/dev/gallery` exists only when `enableDevGallery` is true (ENV_NAME=local, decided in `isDevGalleryEnabled` in `lib/app_bootstrap.dart`); otherwise it is a 404.
- Invalid configuration is handled in `lib/app.dart` (the router builder), so it covers every route.

## Where new behaviour goes

New route or path parameter -> `routes.dart` (constant) and `app_router.dart` (builder). A new protected or public path -> the rules in `auth_guard.dart` and its table test. Tests in `test/router/`.
