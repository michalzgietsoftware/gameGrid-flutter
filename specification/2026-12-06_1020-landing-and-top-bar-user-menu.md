# S17 Landing page, top bar and user menu

**Status:** Done | **Release:** v0.2.0 Auth & Profile | **ID:** S17

**Depends on:** `2026-12-06_0950-route-guard-and-redirects.md`, `2026-12-06_1015-profile-screen-and-change-password.md`

## TLDR

Landing hero with CTAs, the app top bar (logo, sign in/up buttons, or user menu with Profile and Logout).

## Goal

Parity with SCR-LANDING and SCR-TOPBAR.

## Non-goals

- No marketing content beyond the old hero.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-LANDING, SCR-TOPBAR.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/landing_page.dart` | create | hero |
| `lib/components/app_top_bar.dart` | create | `AppTopBar` used by `AppScaffold` on all pages except landing and policies |
| `lib/components/user_menu.dart` | create | popup menu: email label, Profile, Logout (shows 'Logging out...') |
| `lib/components/app_scaffold.dart` | change | `showTopBar` flag |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `landingTagline` | The easiest way to manage your volleyball league. | Najprostszy sposób na prowadzenie ligi siatkówki. |
| `landingGetStarted` | Get Started | Zacznij |
| `topBarSignIn` | Sign In | Zaloguj |
| `topBarSignUp` | Sign Up | Rejestracja |
| `userMenuAccount` | My Account | Moje konto |
| `userMenuLogout` | Logout | Wyloguj |
| `userMenuLoggingOut` | Logging out... | Wylogowywanie... |

## Acceptance criteria

- [x] Landing shows title, tagline and two buttons; Get Started goes to `/register` (hidden when `flags.registerAccount` is off).
- [x] User menu shows the email, Profile and Logout; Logout calls `SessionController.signOut` and ends on `/`.
- [x] Top bar is absent on landing and policy pages.

## Tests to write

- `test/components/user_menu_test.dart`: signed-in vs signed-out rendering, logout
- `test/pages/landing_page_test.dart`: CTA navigation

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One commit for this spec only (branch dev, no PRs)

## Backtrack

Implementation deviations (S17 implemented on `dev`, not committed; Status left as Draft):

1. **`AppScaffold` API.** `title` is nullable and `showTopBar` (default true) was added. With `showTopBar: false` the plain `AppBar` with the title is kept (404, config error, dev gallery, policy pages), and no app bar at all when there is no title (landing). The landing page passes no title. `actions` stay on the top bar in both modes.
2. **Splash.** `SplashPage` builds a plain `Scaffold` with `LoadingView`, not `AppScaffold`, so it has no `showTopBar` argument and is unchanged.
3. **Top bar layout.** `AppTopBar` is an `AppBar` whose title is the brand (logo and app name, link to `/`) followed by the page title. The brand and title are flexible, and the logo sits in a `FittedBox`, so the bar shrinks instead of overflowing. The Sign In and Sign Up buttons use a compact `TextButton` style (48 dp min height, 8 dp horizontal padding). The theme button style is too wide for two buttons beside the brand at 320 dp.
4. **Logout progress.** The popup menu closes when an item is selected, so "Logging out..." shows on the menu button itself, which is disabled while the sign-out runs. The Logout item is not disabled separately.
5. **`SessionController.signOut()` returns `Future<Result<void>>`** (was `Future<void>`; S10 noted that a failed `Err` was dropped). A failed sign-out now shows `appErrorMessage` in a snackbar and re-enables the menu. On success the controller applies `signedOut` at once, before the `signedOut` event arrives. Without this, `context.go('/')` could run while the status was still signedIn and the guard would send the user to `/dashboard`. The event then changes nothing. Tests added to `test/controllers/session_controller_test.dart`, including the `Err` path (a failed sign-out returns the error and keeps the signedIn session).
6. **Logout from a protected page: fixed (owner agreed 2026-12-07).** The auth guard moves a signed-out user off `/profile` or `/dashboard` as soon as the session is signed out, which unmounts the menu. `UserMenu` now captures the `GoRouter` before the sign-out `await` and calls `router.go('/')` on success without touching the context afterwards, so the user ends on `/` on every page. The guard is unchanged. Regression tests: `test/router/auth_guard_widget_test.dart` (logout from `/profile` and `/dashboard` with the real router and guard ends on `/`, LandingPage shown, no `/login`).
7. **Landing page.** `HomePage` (`lib/pages/home_page.dart`) and its `supabaseConfigured` parameter are removed. `LandingPage` replaces it on `/`. No test file existed for `HomePage`. `placeholderWelcome` is still used by the dev gallery and `placeholderNotConfigured` by `ConfigErrorPage`, so no ARB key was removed.
8. **Policy routes.** `PlaceholderPage` got a `showTopBar` parameter (default true), and `_placeholder` in `app_router.dart` passes false for both policy routes.
9. **Email label.** The button shows the email as its visible label. The semantics label is `userMenuAccount` ("My Account"), and the email is a disabled header item in the open menu.
10. **Bundled font in width tests.** `test/helpers/bundled_fonts.dart` (`loadBundledRoboto`, not in the spec) loads the bundled Roboto in the top bar, landing and scaffold tests. flutter_test otherwise draws text in Ahem (one em per glyph), which is about twice as wide as Roboto and gave overflows a phone would not show.
11. **Existing tests updated.** `test/app_smoke_test.dart`: the welcome check is now the landing tagline (EN and PL). `test/router/app_router_test.dart` and `test/router/auth_guard_widget_test.dart`: `HomePage` is now `LandingPage`. `test/pages/auth/login_page_test.dart`: "Zaloguj" is found twice (submit button and top bar). `test/pages/profile/profile_page_test.dart`: the email is found inside `AccountSection` only (the menu shows it too). `test/components/app_scaffold_test.dart`: top bar default and `showTopBar` cases added, Roboto loaded.
12. **Splash, 404 and config error.** The spec named these as pages to pass `showTopBar: false`. `NotFoundPage`, `ConfigErrorPage` and `DevGalleryPage` do; splash has no `AppScaffold` (see item 2).
13. **Files beyond the table.** `lib/controllers/session_controller.dart` (item 5), `lib/pages/placeholder_page.dart`, `lib/pages/not_found_page.dart`, `lib/pages/config_error_page.dart`, `lib/pages/dev_gallery_page.dart`, `lib/router/app_router.dart`, `test/helpers/bundled_fonts.dart`, `test/components/app_top_bar_test.dart`, `test/components/user_menu_test.dart`, `test/pages/landing_page_test.dart`, plus the existing tests listed in item 11. Micro maps: `lib/pages`, `lib/components`, `lib/router`, `lib/controllers`, `test`.
14. **Not done.** `specification/roadmap.md` was not edited (as in S12-S16). No commit, no tag.
15. **Back button and title separator (owner review of v0.3.0, 2026-12-07; owner feedback 2026-12-07: the back button is a content overlay, not in the bar).** The first version put a leading back button in the top bar (and the plain AppBar). Owner feedback: it must not live in the bar. Now `AppScaffold` takes an optional `backPath` and overlays `BackOverlayButton` (`lib/components/back_overlay_button.dart`, `Icons.arrow_back`, tooltip `backButtonTooltip`, 48 dp, semi-opaque surface circle, `context.go(backPath)`) on the top-left corner of the content area, in a Stack with the body as the only non-positioned child, so the body's layout is unchanged (tested with and without `backPath`). `AppTopBar` no longer takes `backPath`; the plain AppBar has no leading button. `Routes.backPathFor(location)` is the one table of back targets: `/leagues/<id>` (the league page and its tabs) -> `Routes.dashboard`, every other route null; `LeagueDetailPage` passes `Routes.backPathFor(Routes.leaguePath(id))`. The button is focusable and labelled; nothing is excluded from semantics. Placement (owner feedback, verifier review 2026-12-07): the button sits at the viewport's top-left (8 dp inset, the side margin left of the centred column), not at the column's corner. Narrow-screen clearance: when the body's left edge (column offset plus the 16 dp gutter) is inside the button's column (right edge 56 dp), the body gets a 64 dp top inset (`backButtonClearance`, button bottom plus 8 dp) so no content intersects the button, on every page state. At and above a body left edge of 56 dp (for example 1400 dp, body at 166 dp) the clearance is zero and the body layout is unchanged. Tests: `test/components/app_scaffold_test.dart` (zero clearance identical at 1400 and 1900 dp; 64 dp shift without intersection at 320, 600 and 800 dp) and `test/pages/league/league_detail_page_test.dart` (no intersection with the name, tab bar, not-found text or error view at 320, 600, 800 and 1400 dp). The dashboard, landing and auth pages have none. The brand and page title are separated by a 1 dp, 20 dp high line (`topBarSeparator`, excluded from semantics). Its gaps are padding inside the flexible brand and title regions, not fixed margins, because fixed margins overflowed at 320 dp with a long email and a title (about 5 dp of slack). Tests: `test/components/app_top_bar_test.dart`, `test/components/app_scaffold_test.dart`, `test/pages/league/league_detail_page_test.dart`.
16. **No back button in the top bar, even on a pushed route (owner feedback 2026-12-08).** Pages are opened with `context.push`, so Flutter's implied leading back button appeared in the bar whenever the Navigator could pop, next to the content overlay (item 15). `AppTopBar` and the `AppScaffold` plain-AppBar fallback now set `automaticallyImplyLeading: false` and have no `leading`. Rule: the top bar never has a back button; back is always `BackOverlayButton` via `AppScaffold.backPath`. Tests: `test/components/app_top_bar_test.dart` and `test/components/app_scaffold_test.dart` push the page (`Navigator.canPop` true) and assert no `BackButton`, `BackButtonIcon` or `arrow_back` inside the AppBar, for the `AppTopBar` path, the `AppScaffold` top bar path (with and without `backPath`) and the plain AppBar path.
