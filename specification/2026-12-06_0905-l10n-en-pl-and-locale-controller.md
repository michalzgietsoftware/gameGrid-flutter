# S02 Localisation EN + PL, locale controller, ARB sync test

**Status:** Done | **Release:** v0.1.0 Foundation | **ID:** S02

**Depends on:** `2026-12-06_0900-app-shell-theme-layout.md`

## TLDR

The ARB pipeline exists (`l10n.yaml`, two ARB files). This spec adds the conventions every later spec relies on: key naming, a shared 'common' key set, a `LocaleController` (system default, user override, persisted) and a test that fails when EN and PL keys diverge.

## Goal

Make 'no hardcoded strings, both ARB files in sync' mechanically enforceable from day one and let the user switch language.

## Non-goals

- No language picker UI placement decision beyond a `LocaleController` API (the control lives in profile, S16, and top bar menu, S17).
- No intl date formatting helpers (each spec formats dates via `DateFormat` with `AppLocalizations.of(context).localeName`).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Q-15 (old app had no i18n; mixed EN/PL leaks).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/l10n/app_en.arb` | change | add common keys |
| `lib/l10n/app_pl.arb` | change | add common keys |
| `lib/controllers/locale_controller.dart` | create | `LocaleController extends ChangeNotifier` |
| `lib/services/preferences_service.dart` | create | thin interface over `shared_preferences` (`getString/setString`) so the controller is testable with a fake |
| `pubspec.yaml` | change | add `shared_preferences` |
| `lib/app.dart` | change | bind `locale` to `LocaleController` |
| `test/l10n/arb_sync_test.dart` | create | parses both ARB files, asserts identical key sets and identical placeholder names |

## Service API

```dart
abstract class PreferencesService {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
  Future<void> remove(String key);
}
```

## Controller API

```dart
class LocaleController extends ChangeNotifier {
  LocaleController(this._prefs);
  Locale? get locale;                 // null = system
  Future<void> load();                // read pref
  Future<void> setLocale(Locale? l);  // persist + notify
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `commonCancel` | Cancel | Anuluj |
| `commonSave` | Save | Zapisz |
| `commonSaving` | Saving... | Zapisywanie... |
| `commonRetry` | Retry | Spróbuj ponownie |
| `commonDelete` | Delete | Usuń |
| `commonEdit` | Edit | Edytuj |
| `commonLoading` | Loading... | Ładowanie... |
| `commonRequired` | {field} is required | Pole {field} jest wymagane |
| `commonLanguage` | Language | Język |

## Acceptance criteria

- [x] Key naming convention documented in `agent_docs/localization.md`: `<area><Thing>` camelCase, e.g. `loginTitle`, `commonCancel`.
- [x] `LocaleController.locale` is `null` (follow system) until `setLocale` is called; value persisted under `pref_locale`.
- [x] ARB sync test is part of `flutter test` and fails on a missing PL key.
- [x] Every key has a `@key` description in the EN file.

## Tests to write

- `test/controllers/locale_controller_test.dart`: default null, set/persist/restore with `FakePreferencesService`
- `test/l10n/arb_sync_test.dart`: key parity EN vs PL

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Deviations from this spec made during implementation (date 2026-12-07):

- `lib/main.dart` is not wired to `LocaleController`: the saved locale is not read at runtime yet. Wiring lands with S16/S17 (language picker).
- `agent_docs/localization.md` edited (key naming convention) because an acceptance criterion requires it; the file is not in the file table.
- Existing one-line `@key` entries in `app_en.arb` were reformatted to multi-line by the JSON rewrite (cosmetic).
- `SharedPreferencesService` (concrete) lives in `lib/services/preferences_service.dart` next to the abstract interface; `FakePreferencesService` lives inside `test/controllers/locale_controller_test.dart`.
- No test for the `locale` binding in `lib/app.dart` (verifier minor).
