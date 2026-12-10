# S78 Foundation follow-ups: wiring, test gaps and avatar semantics

**Status:** Done | **Release:** v0.1.1 Foundation follow-ups | **ID:** S78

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

- [x] `main.dart` builds `AppDependencies`, a loaded `LocaleController` and exposes them via `Dependencies`; a stored locale preference is applied at start.
- [x] Locale binding and config-error-on-deep-route are covered by tests.
- [x] `TeamAvatar` exposes exactly one semantics label in every state (tested).
- [x] The avatar error test no longer relies on default test HTTP behaviour or timing.
- [x] `flutter analyze` clean, `flutter test` green, `flutter build web --release` builds with the four defines.

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] Micro maps / `CLAUDE.md` updated; audit script green
- [x] Roadmap row and dependency graph updated

## Backtrack

- `main.dart` does not call `SharedPreferences.getInstance()` itself. `SharedPreferencesService` (the existing implementation) obtains the instance per call, so `main()` builds `SharedPreferencesService()` and `bootstrapApp` loads the locale through it. Behaviour is the same: the stored locale is applied at start.
- Wiring function is `lib/app_bootstrap.dart` (`bootstrapApp`, `AppBootstrap`), as the spec's example name. It takes an injectable `initializeSupabase` so tests never reach the network. `lib/app.dart` is unchanged; `main.dart` wraps `GameGridApp` in `Dependencies`.
- The config-error-on-deep-route and locale tests extend `test/app_smoke_test.dart` (the spec allows "or extend") instead of creating `test/app_test.dart`. The deep route is set through `platformDispatcher.defaultRouteNameTestValue`.
- The URL-error avatar test does not use `HttpOverrides` as the spec says. It uses a mocked `HttpClient` installed through Flutter's public debug hook `debugNetworkImageHttpClientProvider` (answers 404, no real I/O), restored inside the test body because flutter_test checks painting debug variables before `tearDown`. Added a network "still loading" case with a request that never completes.
- `FakePreferencesService` moved from `test/controllers/locale_controller_test.dart` to `test/fakes/fake_preferences_service.dart` (now used by three test files). The locale test imports it; its assertions are unchanged.
- `agent_docs/architecture.md` said wiring lands with the first feature spec; updated to describe the bootstrap as it now is. Not in the spec's file table.
- `test/components/team_avatar_test.dart` network-state semantics case uses the never-answering client. Checked against the previous `TeamAvatar` (2026-12-07): the semantics tests also pass on the old widget, because `errorBuilder` replaces the failed network image, so the old code already exposed one label in all three states. The `Semantics` wrapper is therefore a defensive change (single label independent of image internals) and the tests are regression guards, not proof of a fixed bug. The S73 verifier note about a duplicate label was not reproducible.
