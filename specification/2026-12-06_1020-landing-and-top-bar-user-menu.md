# S17 Landing page, top bar and user menu

**Status:** Draft | **Release:** v0.2.0 Auth & Profile | **ID:** S17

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

- [ ] Landing shows title, tagline and two buttons; Get Started goes to `/register` (hidden when `flags.registerAccount` is off).
- [ ] User menu shows the email, Profile and Logout; Logout calls `SessionController.signOut` and ends on `/`.
- [ ] Top bar is absent on landing and policy pages.

## Tests to write

- `test/components/user_menu_test.dart`: signed-in vs signed-out rendering, logout
- `test/pages/landing_page_test.dart`: CTA navigation

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
