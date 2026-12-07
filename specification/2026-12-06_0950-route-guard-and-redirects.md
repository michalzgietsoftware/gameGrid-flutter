# S11 Route guard and auth redirects

**Status:** Done | **Release:** v0.2.0 Auth & Profile | **ID:** S11

**Depends on:** `2026-12-06_0925-router-skeleton-and-route-table.md`, `2026-12-06_0945-auth-service-and-session-controller.md`

## TLDR

Implement the go_router `redirect` driven by `SessionController`: protected routes need a session, auth pages redirect signed-in users to `/dashboard`, `/` redirects signed-in users to `/dashboard`. Public routes (`/matches/*`, `/policies/*`) stay open.

## Goal

Replace Astro middleware path lists with one declarative guard.

## Non-goals

- No UI.
- No role checks (S56+).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Section 1 middleware rules; Q-11 (old: unauthenticated to `/`; new: to `/login?redirect=<path>`).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/router/auth_guard.dart` | create | `String? authRedirect(SessionStatus, Uri, FeatureFlags)` and `String? safeRedirectPath(String? raw)` pure functions |
| `lib/router/app_router.dart` | change | wire `refreshListenable: session` and the redirect |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Design notes

**Decision (2026-12-06, owner):** unauthenticated users are redirected to `/login?redirect=<safe in-app path>` (the old app redirected to `/`). The redirect value is untrusted input everywhere it is read (S11 guard, S12 login), so one pure function `safeRedirectPath` validates it and both specs share it. Record: `docs/decisions/0005-auth-login-and-redirects.md`.

## Acceptance criteria

- [x] While `status == unknown` the guard shows a splash route, never flashes `/login`.
- [x] Protected: `/dashboard`, `/leagues/*`, `/profile`. Public: `/`, `/login`, `/register`, `/reset-password`, `/update-password`, `/matches/*`, `/policies/*`.
- [x] Signed-in user on `/`, `/login`, `/register` -> `/dashboard`. Signed-out user on a protected path -> `/login?redirect=<encoded path>`; after login the redirect is honoured (S12) only through `safeRedirectPath`.
- [x] Open-redirect protection: `safeRedirectPath` accepts only an in-app absolute path (starts with exactly one `/`, no `//`, no backslash, no scheme or host, no control characters or whitespace, at most 512 characters, and not `/login` itself); anything else yields `null` (fallback `/dashboard`). The guard builds the `redirect` value only from the requested in-app path.
- [x] `/register` redirects to `/` when `flags.registerAccount` is off.
- [x] `/update-password` is reachable when `recoveryPending` even though the session is signed in.

## Tests to write

- `test/router/auth_guard_test.dart`: table-driven over (status, path) -> expected redirect, including unknown and recovery
- `test/router/safe_redirect_test.dart`: accepts `/dashboard`, `/leagues/abc?tab=teams`; rejects `//evil.com`, `https://evil.com`, `/\evil.com`, `javascript:alert(1)`, `/%2F%2Fevil.com` decoded to `//`, empty, over-long, control characters, `/login?redirect=/login`

## Open questions

None. Resolved 2026-12-06 (see Design notes).

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One commit for this spec only (branch dev, no PRs)

## Backtrack

Implementation deviations from this spec (recorded in the same change):

1. **Splash route and page.** `Routes.splash = '/splash'` (routes.dart) and `lib/pages/splash_page.dart` (SplashPage, a Scaffold around the existing `LoadingView`, so the spinner is labelled with the existing `commonLoading` key). Both were not in the Files table. No new l10n keys.
2. **Unknown status keeps the requested location.** Unknown status sends every path except `/matches/*`, `/policies/*`, `/dev/gallery` (and `/splash` itself) to `/splash?redirect=<encoded requested path and query>`. The splash resolves once the status is known by running the same rules on the carried path, which falls back to `/` when the carried value fails the in-app check. The spec's literal "splash goes to `/dashboard` or `/`" would drop deep links (`/leagues/*`) and turn a signed-out `/dashboard` visit into `/` instead of `/login?redirect=`. The splash target uses the shared in-app check (`_inAppPath`) without the `/login` exclusion, so a signed-out reload of `/login` or `/login?redirect=/dashboard` stays on the login page, and a signed-in `/login` ends on `/dashboard`. `safeRedirectPath` (the S12 consumer) keeps the `/login` exclusion. The shared check lives in `lib/router/auth_guard.dart`.
3. **Recovery on the auth pages.** Signed in with `recoveryPending`, `/`, `/login` and `/register` redirect to `/update-password` instead of `/dashboard`. Reason: auth emails use `SITE_URL` (`/`) as `redirectTo` (`SupabaseAuthService`), so a recovery link would otherwise land on `/dashboard` and S15 would never be reached. The spec's table only says `/update-password` stays reachable. Owner to confirm.
4. **Feature flag.** `FeatureFlags.registerAccount` already exists (on for local, integration and prod). No flag was added, so decision 0003 was not applied to it.
5. **Wiring.** `GameGridApp` takes required `session` and `flags` (passed to `createRouter` as `refresh` and the `authRedirect` closure). `main.dart` passes them from `boot.dependencies`. `test/app_smoke_test.dart` starts the session (signed in or signed out) for valid configs.
6. **Malformed escapes.** `safeRedirectPath` also rejects values where `Uri.decodeComponent` throws `ArgumentError` (for example a truncated `%E0`), not only `FormatException`.
7. **Files added beyond the table:** `lib/router/auth_guard.dart`, `lib/pages/splash_page.dart`, `test/router/auth_guard_test.dart`, `test/router/safe_redirect_test.dart`, `test/router/auth_guard_widget_test.dart`; micro maps `lib/router/CLAUDE.md`, `lib/pages/CLAUDE.md`, `test/CLAUDE.md` updated.
