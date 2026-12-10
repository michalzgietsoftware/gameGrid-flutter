# S06 go_router skeleton and route table

**Status:** Done | **Release:** v0.1.0 Foundation | **ID:** S06

**Depends on:** `2026-12-06_0900-app-shell-theme-layout.md`

## TLDR

Create `AppRouter` with the full legacy route table as named routes pointing at a `PlaceholderPage` each, a 404 page, and a `refreshListenable` hook the auth guard (S11) plugs into. Path parameters keep the legacy shape so old shared links (`/matches/<uuid>`) keep working.

## Goal

Fix the URL contract once; feature specs only replace the placeholder builder.

## Non-goals

- No redirect logic (S11).
- No page content.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Section 1 route table (all rows).
- SCR-MATCH and SCR-POLICY paths must not change (QR codes, store listings).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/router/app_router.dart` | create | `GoRouter createRouter({Listenable? refresh, RedirectFn? redirect})` |
| `lib/router/routes.dart` | create | `abstract class Routes` constants: `landing '/'`, `login`, `register`, `resetPassword`, `updatePassword`, `profile`, `dashboard`, `league '/leagues/:leagueId'`, `match '/matches/:matchId'`, `policyVolleyref`, `policyVolleyrefPl` |
| `lib/pages/placeholder_page.dart` | create | shows route name; removed as features land |
| `lib/pages/not_found_page.dart` | create | 404 with link home |
| `lib/app.dart` | change | use `createRouter` |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] All routes in the section-1 table exist (except `/api-test` and `/api/**`).
- [x] `/leagues/:leagueId` accepts `?tab=teams|schedule|standings`.
- [x] Web: path URL strategy (no `#`) via `usePathUrlStrategy()` in `main.dart`; hosting rewrite rule documented (S53).
- [x] Unknown paths show `NotFoundPage`.

## Tests to write

- `test/router/app_router_test.dart`: each path resolves to its placeholder; unknown path -> 404; query param tab parsed

## Open questions

- Path URL strategy needs a catch-all rewrite on the host (all paths -> `index.html`); recorded in S53.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/CLAUDE.md`; this repo uses CLAUDE.md) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Deviations from this spec made during implementation (date 2026-12-07):

- Four ARB keys added in EN and PL (`routerPlaceholderBody`, `notFoundTitle`, `notFoundBody`, `notFoundGoHome`) although the spec lists no new l10n keys; the 404 and placeholder pages need localized text.
- `/` builds `HomePage(supabaseConfigured: true)` instead of a placeholder, to keep the existing smoke test; safe because the `MaterialApp.router` builder in `app.dart` replaces every route with `ConfigErrorPage` when config is invalid (S03 handoff). That builder is not covered by a test on a deep route.
- Added `lib/router/CLAUDE.md`, and `flutter_web_plugins` as a direct dependency in `pubspec.yaml` (needed by `usePathUrlStrategy`). The hosting rewrite criterion is met by the existing SPA fallback in `netlify.toml`.
- The league placeholder shows the parsed tab name as non-localized technical text (placeholder only).
