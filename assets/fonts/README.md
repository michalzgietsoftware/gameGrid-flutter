# Bundled fonts

Roboto, the UI typeface of the app. The family name is `AppTypography.family` in `lib/design/typography.dart`; the files are registered in `pubspec.yaml` under that family.

| File | Weight |
|---|---|
| `Roboto-Light.ttf` | 300 |
| `Roboto-Regular.ttf` | 400 |
| `Roboto-Medium.ttf` | 500 |
| `Roboto-Bold.ttf` | 700 |

Thin (100) is not bundled: the theme does not use it.

## Licence

Roboto by Christian Robertson, copyright Google Inc., from Google Fonts. Licensed under the **Apache License, Version 2.0** (https://www.apache.org/licenses/LICENSE-2.0). The files are redistributed unchanged.

## Provenance

Copied once from the referee app (`refereeApp`, tag `v0.6.0`, commit `c88b4dfc`, path `assets/fonts/`). Not loaded from the network: the app never fetches fonts at runtime.
