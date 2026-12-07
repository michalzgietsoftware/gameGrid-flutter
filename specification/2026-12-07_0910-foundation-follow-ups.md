# S78 Foundation follow-ups: wiring, test gaps and avatar semantics

**Status:** Approved | **Release:** v0.1.1 Foundation follow-ups | **ID:** S78

**Depends on:** `2026-12-06_0905-l10n-en-pl-and-locale-controller.md`, `2026-12-06_0920-service-fake-pattern-and-test-harness.md`, `2026-12-06_0900a-app-branding-and-default-team-logo.md`

## TLDR

Closes the `minor` findings left open after v0.1.0: `main.dart` does not yet build `AppDependencies` or `LocaleController`; `app.dart` has no tests for locale binding and the config-error screen on deep routes; `TeamAvatar` can announce its label twice; the avatar error-URL test depends on a timing hack.

## Goal

The app that starts is the app that is tested: real wiring for preferences, flags and locale, with the gaps covered.

## Non-goals

- No new screens, no Supabase or auth work, no locale switcher UI (lands with S17 top bar / S16 profile).
- No change to `AppDependencies` contents beyond what wiring needs.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/main.dart` | change | stays thin: obtain `SharedPreferences`, build `AppDependencies` (preferences service + `FeatureFlags.forEnv(config.env)`) and a loaded `LocaleController`, wrap the app in `Dependencies`. Put any logic in a small testable function (for example `lib/app_bootstrap.dart`), not in `main()` |
| `lib/app.dart` | change only if wiring needs it | keep `localeController` as the locale source |
| `lib/components/team_avatar.dart` | change | one semantics node with `teamAvatarSemantics` for network and fallback image: label on an outer `Semantics`, inner images excluded from semantics |
| `test/app_test.dart` (or extend `test/app_smoke_test.dart`) | create | (1) changing `LocaleController` locale re-renders in the new language (EN <-> PL); (2) invalid config shows `ConfigErrorPage` on `/` and on a deep route; (3) valid config shows the router content |
| `test/app_bootstrap_test.dart` | create (if a bootstrap function is added) | builds dependencies from a fake preferences store; a stored locale is restored; flags follow `AppEnv` (null env: all off) |
| `test/components/team_avatar_test.dart` | change | URL error case uses a deterministic fake HTTP response (`HttpOverrides` returning 404), no real delay; add a semantics test: exactly one label node for default, network and fallback states |
| `lib/components/CLAUDE.md`, `lib/CLAUDE.md` or root `CLAUDE.md`, `test/CLAUDE.md` | change | list new files |

## Acceptance criteria

- [ ] `main.dart` builds `AppDependencies`, a loaded `LocaleController` and exposes them via `Dependencies`; a stored locale preference is applied at start.
- [ ] Locale binding and config-error-on-deep-route are covered by tests.
- [ ] `TeamAvatar` exposes exactly one semantics label in every state (tested).
- [ ] The avatar error test no longer relies on default test HTTP behaviour or timing.
- [ ] `flutter analyze` clean, `flutter test` green, `flutter build web --release` builds with the four defines.

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] Micro maps / `CLAUDE.md` updated; audit script green
- [ ] Roadmap row and dependency graph updated

## Backtrack

(none yet)
