# S11 Route guard and auth redirects

**Status:** Approved | **Release:** v0.2.0 Auth & Profile | **ID:** S11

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

- [ ] While `status == unknown` the guard shows a splash route, never flashes `/login`.
- [ ] Protected: `/dashboard`, `/leagues/*`, `/profile`. Public: `/`, `/login`, `/register`, `/reset-password`, `/update-password`, `/matches/*`, `/policies/*`.
- [ ] Signed-in user on `/`, `/login`, `/register` -> `/dashboard`. Signed-out user on a protected path -> `/login?redirect=<encoded path>`; after login the redirect is honoured (S12) only through `safeRedirectPath`.
- [ ] Open-redirect protection: `safeRedirectPath` accepts only an in-app absolute path (starts with exactly one `/`, no `//`, no backslash, no scheme or host, no control characters or whitespace, at most 512 characters, and not `/login` itself); anything else yields `null` (fallback `/dashboard`). The guard builds the `redirect` value only from the requested in-app path.
- [ ] `/register` redirects to `/` when `flags.registerAccount` is off.
- [ ] `/update-password` is reachable when `recoveryPending` even though the session is signed in.

## Tests to write

- `test/router/auth_guard_test.dart`: table-driven over (status, path) -> expected redirect, including unknown and recovery
- `test/router/safe_redirect_test.dart`: accepts `/dashboard`, `/leagues/abc?tab=teams`; rejects `//evil.com`, `https://evil.com`, `/\evil.com`, `javascript:alert(1)`, `/%2F%2Fevil.com` decoded to `//`, empty, over-long, control characters, `/login?redirect=/login`

## Open questions

None. Resolved 2026-12-06 (see Design notes).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
