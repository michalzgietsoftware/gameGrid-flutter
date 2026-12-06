# lib/l10n/ - localization

**Responsibility:** translated strings (English template + Polish) and the generated `AppLocalizations`.

## File map

```
app_en.arb   - template ARB (keys, descriptions, placeholders)
app_pl.arb   - Polish translations; must have exactly the same keys as app_en.arb
generated/   - output of `flutter gen-l10n` (committed; never edit by hand)
```

Config: `l10n.yaml` at the repo root. Details: `agent_docs/localization.md`.

## Invariants

- Every key exists in both ARB files. Descriptions (`@key`) only in `app_en.arb`.
- After editing an ARB file run `flutter gen-l10n` and commit the generated output; CI fails on drift.
- Never hardcode user-facing strings in Dart.

## Where new behaviour goes

New string -> both ARB files, then `flutter gen-l10n`. New language -> `app_<code>.arb` plus an entry here.
