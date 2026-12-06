# Localization

- Flutter official l10n. Config in `l10n.yaml`: ARB dir `lib/l10n`, template `app_en.arb`, output `lib/l10n/generated/app_localizations.dart` (class `AppLocalizations`).
- Languages: English (template) and Polish. Both ARB files must contain exactly the same keys.
- Keys are lowerCamelCase, grouped by prefix per feature (`leagueCreateTitle`, `matchScoreLabel`). Every key in `app_en.arb` has an `@key` description; use ICU placeholders / plurals instead of string concatenation.
- Use in widgets: `AppLocalizations.of(context).key`. Never hardcode user-facing strings; this includes error messages and semantics labels.
- Workflow: edit both ARB files -> `flutter gen-l10n` -> commit the generated output.
- Drift check: CI runs `flutter gen-l10n` and fails if `git diff` shows changes in `lib/l10n/generated/`.
- Dates, numbers: `intl` formatters with the active locale.
