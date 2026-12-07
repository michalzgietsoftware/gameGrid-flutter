# lib/router/ - route table (URL contract)

**Responsibility:** the go_router configuration: every path of the app, its path parameters and query parameters. Routes only; no screen content and no Supabase access.

## File map

```
routes.dart     - abstract class Routes (path constants: landing, login, register, resetPassword, updatePassword, profile, dashboard, league, match, policyVolleyref, policyVolleyrefPl, devGallery); enum LeagueTab (?tab=teams|schedule|standings)
app_router.dart - createRouter({refresh, redirect, enableDevGallery, localeController}): GoRouter with the full route table, NotFoundPage as errorBuilder; /dev/gallery registered only when enableDevGallery is true; RedirectFn typedef
```

## Who calls whom

`lib/app.dart` calls `createRouter()`. Route builders create pages in `lib/pages/` (currently `PlaceholderPage`, `HomePage`). The auth guard (S11) passes `refresh` and `redirect`.

## Invariants

- Paths keep the legacy shapes (`/matches/:matchId`, `/policies/volleyref/pl`): old shared links and QR codes must keep working. Do not rename a path.
- Every route in the legacy table exists; `/api-test` and `/api/**` are not ported.
- Adding a screen: replace the `PlaceholderPage` builder of its route in `app_router.dart`; do not add a second route for the same path.
- Redirects are UX only; RLS enforces access.
- `/dev/gallery` exists only when `enableDevGallery` is true (ENV_NAME=local, decided in `isDevGalleryEnabled` in `lib/app_bootstrap.dart`); otherwise it is a 404.
- Invalid configuration is handled in `lib/app.dart` (the router builder), so it covers every route.

## Where new behaviour goes

New route or path parameter -> `routes.dart` (constant) and `app_router.dart` (builder). Tests in `test/router/`.
