import 'package:flutter/material.dart';

import 'component_tokens.dart';
import 'theme_components.dart';
import 'typography.dart';

/// Light and dark Material 3 themes: the referee app's look (palette, bundled
/// Roboto, one component format). Colours come from `palette.dart` through
/// [AppComponentColors]. The seed-based scheme of the placeholder theme is gone.
abstract final class AppTheme {
  static ThemeData light() => _build(AppComponentColors.light);

  static ThemeData dark() => _build(AppComponentColors.dark);

  static ThemeData _build(AppComponentColors c) {
    final base = c.brightness == Brightness.dark
        ? ColorScheme.dark()
        : ColorScheme.light();
    final scheme = base.copyWith(
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.accentFill,
      secondary: c.accentSecondary,
      onSecondary: c.onSecondary,
      surface: c.surface,
      surfaceContainerHighest: c.surfaceVariant,
      onSurface: c.textPrimary,
      error: c.stateInactive,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: c.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.background,
      cardColor: c.surface,
      dividerColor: c.border,
      textTheme: AppTypography.textTheme(
        primary: c.textPrimary,
        secondary: c.textSecondary,
      ),
      appBarTheme: AppThemeComponents.appBar(c),
      elevatedButtonTheme: AppThemeComponents.elevatedButton(c),
      filledButtonTheme: AppThemeComponents.filledButton(c),
      outlinedButtonTheme: AppThemeComponents.outlinedButton(c),
      textButtonTheme: AppThemeComponents.textButton(c),
      segmentedButtonTheme: AppThemeComponents.segmentedButton(c),
      chipTheme: AppThemeComponents.chip(c),
      dialogTheme: AppThemeComponents.dialog(c),
      bottomSheetTheme: AppThemeComponents.bottomSheet(c),
      listTileTheme: AppThemeComponents.listTile(c),
      snackBarTheme: AppThemeComponents.snackBar(c),
      inputDecorationTheme: AppThemeComponents.inputDecoration(c),
      navigationRailTheme: AppThemeComponents.navigationRail(c),
      navigationBarTheme: AppThemeComponents.navigationBar(c),
      cardTheme: AppThemeComponents.card(c),
      iconTheme: IconThemeData(
        color: c.textPrimary,
        size: AppComponentTokens.iconSize,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        elevation: AppComponentTokens.fabElevation,
      ),
    );
  }
}
