# lib/design/ - design tokens and themes

**Responsibility:** the single source for colours, spacing, radii, layout limits and the Material 3 themes. Placeholder values until the final brand design; restyle here only.

## File map

```
tokens.dart    - AppColors (seed, planned/started/finished), AppSpacing, AppRadius, AppLayout (max content width, wide breakpoint, feedback icon and skeleton row sizes, logo size)
app_theme.dart - AppTheme.light() / AppTheme.dark() via ColorScheme.fromSeed
```

## Who calls whom

`lib/app.dart` -> `AppTheme`. `lib/components` and pages -> tokens. Nothing here imports Supabase, controllers or services.

## Invariants

- Literal colour and spacing numbers appear only in this folder.
- Plain Dart constants; no theming package.
- Status colours are defined once in `AppColors`.

## Where new behaviour goes

New token -> `tokens.dart`. New theme variant -> `app_theme.dart`. Widgets that use tokens -> lib/components.
