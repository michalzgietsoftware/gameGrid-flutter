# lib/design/ - design tokens and themes

**Responsibility:** the single source for colours, spacing, radii, layout limits, component sizes and the Material 3 themes. The palette is a one-time port of the referee app's v0.6.0 look (S80, `c88b4dfc`); restyle here only.

## File map

```
palette.dart          - the ONLY hex literals: AppPaletteLight / AppPaletteDark (shared tokens, backdrop*, nav*), AppPaletteFixed (planned/started/finished, success, white, black, gold, onGold)
tokens.dart           - AppColors (context-aware accessors built on the palette; static planned/started/finished/success/onSuccess/textOnFill/gold/onGold), AppSpacing, AppRadius, AppLayout
component_tokens.dart - AppComponentTokens: card, control, chip, list tile, icon, elevation, navigation bar, backdrop opacities
typography.dart       - AppTypography: bundled Roboto family, style() helper, full text theme
tonal_button_style.dart - tonalButtonStyle(context, {minimumSize}) (S162): blue style for FilledButton.tonal / tonalIcon, which would otherwise read the gold FilledButton theme
theme_components.dart - AppComponentColors (light/dark palette inputs) and AppThemeComponents (card, dialog, sheet, snackbar, app bar, navigation rail/bar, list tile, input, chip, segmented, filled/outlined/text/elevated button)
app_theme.dart        - AppTheme.light() / AppTheme.dark(): explicit ColorScheme, scaffold colour, text theme and every component theme
backdrop.dart         - AppBackdrop({child, flat}): painted page backdrop (default) or the flat page colour; same Stack shape in both modes (no remount on toggle)
backdrop_painter.dart - AppBackdropPainter: gradient, tilted panel and two swooshes, geometry as fractions of the size; shouldRepaint on colour/opacity change
```

Fonts: `assets/fonts/` (Roboto, Apache 2.0, see its README).

## Who calls whom

`lib/app.dart` -> `AppTheme`. `lib/components` and pages -> `tokens.dart` / `component_tokens.dart`, and pages / components -> `tonal_button_style.dart` (S162). `backdrop.dart` -> `backdrop_painter.dart`, `tokens.dart`, `component_tokens.dart`. `theme_components.dart` -> palette, tokens, typography. Nothing here imports Supabase, controllers or services.

## Invariants

- Hex colour literals (`Color(0x...)`) appear only in `palette.dart` (enforced by test/design/palette_usage_test.dart). Widgets and themes use `AppColors` or the palette classes.
- Literal spacing and radius numbers live here (tokens, component tokens, typography); reuse `AppSpacing` / `AppRadius` where the value matches.
- No `ColorScheme.fromSeed`. No google_fonts or runtime font loading.
- Plain Dart constants; no theming package.
- Text colour pairs must meet contrast (test/design/palette_test.dart): text 4.5:1 on background and surface, borderStrong 3:1, white on accentFill and success 4.5:1, onGold on gold 4.5:1 (S162: `AppColors.gold` / `onGold` fill every FilledButton, one value in both themes), status colours 3:1 on surface.

## Where new behaviour goes

New colour -> `palette.dart` (both palettes) plus an accessor in `tokens.dart` and a row in the palette test. New component size -> `component_tokens.dart`. New theme variant -> `app_theme.dart`. Widgets that use tokens -> lib/components.
