# S05 Service/fake pattern, dependency injection and widget-test harness

**Status:** Done | **Release:** v0.1.0 Foundation | **ID:** S05

**Depends on:** `2026-12-06_0910-supabase-bootstrap-and-app-config.md`, `2026-12-06_0915-result-and-app-error-types.md`

## TLDR

Define how services are declared (abstract interface in `lib/services/`, Supabase implementation in `lib/services/supabase/`, hand-written fake in `test/fakes/`), how they are injected (constructor injection; an `AppDependencies` holder exposed through one `InheritedWidget`, no GlobalKey, no service locator) and ship the `pumpApp` test helper.

## Goal

Make every later controller testable without a network and give agents one copy-paste pattern.

## Non-goals

- No concrete domain service (those come with each feature spec).
- No state-management package; `ChangeNotifier` + `ValueNotifier` only.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Section 0 and section 8: the old Node layer is replaced by services; RLS is now the only server-side guard.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/app_dependencies.dart` | create | `AppDependencies` (holds service interfaces) + `Dependencies.of(context)` `InheritedWidget` |
| `lib/services/supabase/README.md` | create | one paragraph: Supabase calls only here, every method returns `Future<Result<T>>` |
| `lib/controllers/base_controller.dart` | create | `LoadableController` mixin: `ViewState {idle, loading, ready, error}`, `AppError? error`, guard against notify-after-dispose |
| `test/fakes/fake_supabase_helpers.dart` | create | helpers to build `Ok`/`Err` quickly; recording fakes |
| `test/helpers/pump_app.dart` | create | `pumpApp(tester, child, {AppDependencies deps, Locale locale})` wrapping `MaterialApp` with l10n delegates and `AppTheme` |
| `lib/CLAUDE.md` | create | micro map: where services, fakes, controllers live; rule 'services return Result' |

## Service API

None in this spec.

## Controller API

```dart
mixin LoadableController on ChangeNotifier {
  ViewState get state;
  AppError? get error;
  Future<void> run(Future<Result<void>> Function() action); // sets loading, maps Err to error, notifies
}
```

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] `LoadableController` implemented and unit-tested (loading -> ready, loading -> error, dispose safety).
- [x] `pumpApp` renders a widget with EN and PL locales.
- [x] Pattern documented in `agent_docs/architecture.md` (services, fakes, DI, controller lifecycle owned by the page `State`).
- [x] Lint rule or review checklist item: no import of `supabase_flutter` outside `lib/services/` (per-area implementations in `lib/services/supabase/`).

## Tests to write

- `test/controllers/base_controller_test.dart`: state transitions, dispose safety
- `test/helpers/pump_app_test.dart`: smoke

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/CLAUDE.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Deviations from this spec made during implementation (date 2026-12-07):

- Micro map created as `lib/CLAUDE.md` (the spec said `lib/AGENTS.md`; the repo convention is CLAUDE.md).
- Acceptance criterion about `supabase_flutter` imports reworded to 'no import outside `lib/services/`'; the original wording ('outside `lib/services/supabase/` and `lib/main.dart`') was already false for `supabase_provider.dart` (S03) and `error_mapper.dart` (S04). Enforced as a review checklist item, not a lint rule.
- `AppDependencies` holds only `PreferencesService` (flags added by S08); `main.dart` and `GameGridApp` do not read `Dependencies` yet. Wiring lands with the first feature spec.
- `LoadableController.run` has a `_runId` guard against overlapping runs (not in the spec); the action must return a `Result` and must not throw.
- `FakePreferencesService` stays in `test/controllers/locale_controller_test.dart`; `pump_app_test.dart` uses its own no-op prefs fake.
