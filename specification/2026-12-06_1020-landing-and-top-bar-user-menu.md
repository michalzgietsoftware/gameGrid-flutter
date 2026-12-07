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
15. **Back button and title separator (owner review of v0.3.0, 2026-12-07).** `AppScaffold` and `AppTopBar` take an optional `backPath`. When set, the app bar shows a leading back button (`TopBarBackButton`, `Icons.arrow_back`, tooltip `topBarBack`) that calls `context.go(backPath)`, because pages open with `context.go` and the bar has no route to pop. The plain AppBar branch (`showTopBar: false`) uses the same widget. `LeagueDetailPage` passes `Routes.dashboard`; the dashboard has none. The brand and page title are separated by a 1 dp, 20 dp high line (`topBarSeparator`, excluded from semantics). Its gaps are padding inside the flexible brand and title regions, not fixed margins, because fixed margins overflowed at 320 dp with a long email and a title (about 5 dp of slack). Tests: `test/components/app_top_bar_test.dart`, `test/components/app_scaffold_test.dart`, `test/pages/league/league_detail_page_test.dart`.
