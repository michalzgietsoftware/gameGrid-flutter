import 'package:flutter/material.dart';

import 'component_tokens.dart';
import 'palette.dart';
import 'tokens.dart';
import 'typography.dart';

/// Palette colours for one brightness: the inputs of the component themes.
/// Holds palette values only, so the builders in [AppThemeComponents] stay pure.
class AppComponentColors {
  const AppComponentColors({
    required this.brightness,
    required this.primary,
    required this.onPrimary,
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accentPrimary,
    required this.accentFill,
    required this.accentSecondary,
    required this.onSecondary,
    required this.navSelected,
    required this.navSelectedTint,
    required this.stateInactive,
  });

  /// Light theme colours.
  static const light = AppComponentColors(
    brightness: Brightness.light,
    primary: AppPaletteLight.accentFill,
    onPrimary: AppPaletteFixed.white,
    background: AppPaletteLight.background,
    surface: AppPaletteLight.surface,
    surfaceVariant: AppPaletteLight.surfaceVariant,
    border: AppPaletteLight.border,
    borderStrong: AppPaletteLight.borderStrong,
    textPrimary: AppPaletteLight.textPrimary,
    textSecondary: AppPaletteLight.textSecondary,
    textTertiary: AppPaletteLight.textTertiary,
    accentPrimary: AppPaletteLight.accentPrimary,
    accentFill: AppPaletteLight.accentFill,
    accentSecondary: AppPaletteLight.accentSecondary,
    onSecondary: AppPaletteFixed.white,
    navSelected: AppPaletteLight.navSelected,
    navSelectedTint: AppPaletteLight.navSelectedTint,
    stateInactive: AppPaletteLight.stateInactive,
  );

  /// Dark theme colours.
  static const dark = AppComponentColors(
    brightness: Brightness.dark,
    primary: AppPaletteDark.accentPrimary,
    // White in both themes, as the referee app sets it.
    onPrimary: AppPaletteFixed.white,
    background: AppPaletteDark.background,
    surface: AppPaletteDark.surface,
    surfaceVariant: AppPaletteDark.surfaceVariant,
    border: AppPaletteDark.border,
    borderStrong: AppPaletteDark.borderStrong,
    textPrimary: AppPaletteDark.textPrimary,
    textSecondary: AppPaletteDark.textSecondary,
    textTertiary: AppPaletteDark.textTertiary,
    accentPrimary: AppPaletteDark.accentPrimary,
    accentFill: AppPaletteDark.accentFill,
    accentSecondary: AppPaletteDark.accentSecondary,
    onSecondary: AppPaletteFixed.black,
    navSelected: AppPaletteDark.navSelected,
    navSelectedTint: AppPaletteDark.navSelectedTint,
    stateInactive: AppPaletteDark.stateInactive,
  );

  final Brightness brightness;

  /// ColorScheme.primary (light: filled accent; dark: accent text colour).
  final Color primary;
  final Color onPrimary;
  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color accentPrimary;
  final Color accentFill;
  final Color accentSecondary;
  final Color onSecondary;
  final Color navSelected;
  final Color navSelectedTint;
  final Color stateInactive;
}

/// Component themes: one format for every control, applied at theme level.
/// Ported from the referee app (`ref_theme_components.dart`, `c88b4dfc`).
abstract final class AppThemeComponents {
  static const _controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(
      Radius.circular(AppComponentTokens.controlRadius),
    ),
  );

  static const _buttonMinSize = Size(64, AppComponentTokens.controlMinHeight);

  static const _buttonPadding = EdgeInsets.symmetric(
    horizontal: AppComponentTokens.buttonHorizontalPadding,
    vertical: AppComponentTokens.controlVerticalPadding,
  );

  static final _buttonText = AppTypography.style(
    fontSize: 16,
    fontWeight: FontWeight.w500,
  );

  // Surfaces ------------------------------------------------------------------

  /// Card: surface fill, 1 dp border, no tint. Elevation 0 in dark (the border
  /// carries the separation), a subtle shadow in light.
  static CardThemeData card(AppComponentColors c) {
    return CardThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: c.brightness == Brightness.dark
          ? 0
          : AppComponentTokens.cardElevationLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppComponentTokens.surfaceRadius),
        side: BorderSide(
          color: c.border,
          width: AppComponentTokens.outlineWidth,
        ),
      ),
    );
  }

  /// Dialog: surface, 16 dp radius, prominent elevation.
  static DialogThemeData dialog(AppComponentColors c) {
    return DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: AppComponentTokens.dialogElevation,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppComponentTokens.dialogRadius),
      ),
    );
  }

  /// Sheet: surface, 24 dp top radius, 32 x 4 drag handle.
  static BottomSheetThemeData bottomSheet(AppComponentColors c) {
    return BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppComponentTokens.sheetRadius),
        ),
      ),
      showDragHandle: true,
      dragHandleColor: c.borderStrong,
      dragHandleSize: AppComponentTokens.dragHandleSize,
    );
  }

  /// Snackbar: floating, surface fill, 8 dp radius.
  static SnackBarThemeData snackBar(AppComponentColors c) {
    return SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.surface,
      contentTextStyle: AppTypography.style(fontSize: 14, color: c.textPrimary),
      actionTextColor: c.accentPrimary,
      shape: _controlShape,
    );
  }

  /// App bar: surface fill, 1 dp bottom border, no elevation or tint.
  static AppBarTheme appBar(AppComponentColors c) {
    return AppBarTheme(
      backgroundColor: c.surface,
      foregroundColor: c.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      shape: Border(bottom: BorderSide(color: c.border)),
      titleTextStyle: AppTypography.style(
        fontSize: 20,
        fontWeight: FontWeight.w400,
        color: c.textPrimary,
      ),
    );
  }

  // Navigation ----------------------------------------------------------------

  /// Navigation rail: no fill (S131, the page background shows through), selected item in
  /// navSelected on a pill.
  static NavigationRailThemeData navigationRail(AppComponentColors c) {
    return NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      indicatorColor: c.navSelectedTint,
      selectedIconTheme: IconThemeData(
        color: c.navSelected,
        size: AppComponentTokens.iconSize,
      ),
      unselectedIconTheme: IconThemeData(
        color: c.textSecondary,
        size: AppComponentTokens.iconSize,
      ),
      selectedLabelTextStyle: TextStyle(
        color: c.navSelected,
        fontWeight: FontWeight.w500,
      ),
      unselectedLabelTextStyle: TextStyle(color: c.textSecondary),
    );
  }

  /// Navigation bar (Material 3): surface fill, no elevation, selected item in
  /// navSelected on a navSelectedTint pill, labels always shown.
  static NavigationBarThemeData navigationBar(AppComponentColors c) {
    return NavigationBarThemeData(
      height: AppComponentTokens.navigationBarHeight,
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      indicatorColor: c.navSelectedTint,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? c.navSelected : c.textSecondary,
          size: AppComponentTokens.iconSize,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return AppTypography.style(
          fontSize: 13,
          fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
          color: selected ? c.navSelected : c.textSecondary,
        );
      }),
    );
  }

  // Lists and fields ----------------------------------------------------------

  /// List tile: minimum 56 dp, 16 dp horizontal padding.
  static ListTileThemeData listTile(AppComponentColors c) {
    return ListTileThemeData(
      minTileHeight: AppComponentTokens.listTileMinHeight,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppComponentTokens.listTileHorizontalPadding,
      ),
      textColor: c.textPrimary,
      iconColor: c.textTertiary,
    );
  }

  /// Text field: filled with surface, 1 dp strong border, accent when focused.
  static InputDecorationTheme inputDecoration(AppComponentColors c) {
    OutlineInputBorder border(Color color, double width) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppComponentTokens.controlRadius),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppComponentTokens.inputHorizontalPadding,
        vertical: AppComponentTokens.controlVerticalPadding,
      ),
      labelStyle: TextStyle(color: c.textSecondary),
      hintStyle: TextStyle(color: c.textTertiary),
      enabledBorder: border(c.borderStrong, AppComponentTokens.outlineWidth),
      focusedBorder: border(c.accentPrimary, 2),
      errorBorder: border(c.stateInactive, AppComponentTokens.outlineWidth),
      focusedErrorBorder: border(c.stateInactive, 2),
      disabledBorder: border(c.border, AppComponentTokens.outlineWidth),
    );
  }

  // Chips and buttons ---------------------------------------------------------

  /// Chip: pill, selected = gold with onGold text (S167), no check icon. The
  /// 40 dp visual height is enforced by the chip widget (ChipThemeData has no
  /// height property).
  static ChipThemeData chip(AppComponentColors c) {
    return ChipThemeData(
      backgroundColor: c.surface,
      selectedColor: AppColors.gold,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(
        horizontal: AppComponentTokens.chipHorizontalPadding,
      ),
      shape: StadiumBorder(
        side: BorderSide(
          color: c.borderStrong,
          width: AppComponentTokens.outlineWidth,
        ),
      ),
      labelStyle: AppTypography.style(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        // FilterChip and RawChip read only labelStyle, so the selected colour
        // is resolved here (ChoiceChip would also use secondaryLabelStyle).
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.onGold
              : c.textPrimary,
        ),
      ),
      secondaryLabelStyle: AppTypography.style(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: AppColors.onGold,
      ),
      brightness: c.brightness,
    );
  }

  /// Segmented button: accentFill when selected, 8 dp radius, strong outline.
  static SegmentedButtonThemeData segmentedButton(AppComponentColors c) {
    return SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        foregroundColor: c.textPrimary,
        backgroundColor: c.surface,
        selectedForegroundColor: AppColors.textOnFill,
        selectedBackgroundColor: c.accentFill,
        side: BorderSide(
          color: c.borderStrong,
          width: AppComponentTokens.outlineWidth,
        ),
        shape: _controlShape,
        minimumSize: const Size(0, AppComponentTokens.controlMinHeight),
      ),
    );
  }

  /// Primary button: gold with near-black text (S162), 16 sp w500, 8 dp radius.
  static FilledButtonThemeData filledButton(AppComponentColors c) {
    return FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.onGold,
        disabledBackgroundColor: c.border,
        disabledForegroundColor: c.textTertiary,
        elevation: 0,
        shape: _controlShape,
        minimumSize: _buttonMinSize,
        padding: _buttonPadding,
        textStyle: _buttonText,
      ),
    );
  }

  /// Secondary button: 1.5 dp borderStrong outline, textPrimary text.
  static OutlinedButtonThemeData outlinedButton(AppComponentColors c) {
    return OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.textPrimary,
        side: BorderSide(
          color: c.borderStrong,
          width: AppComponentTokens.outlineButtonWidth,
        ),
        shape: _controlShape,
        minimumSize: _buttonMinSize,
        padding: _buttonPadding,
        textStyle: _buttonText,
      ),
    );
  }

  /// Tertiary button: accentPrimary text, no outline.
  static TextButtonThemeData textButton(AppComponentColors c) {
    return TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accentPrimary,
        shape: _controlShape,
        minimumSize: _buttonMinSize,
        padding: _buttonPadding,
        textStyle: _buttonText,
      ),
    );
  }

  /// Elevated button: 8 dp radius, subtle elevation, 16 sp w500 text.
  static ElevatedButtonThemeData elevatedButton(AppComponentColors c) {
    return ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        shape: _controlShape,
        elevation: AppComponentTokens.cardElevationLight,
        padding: _buttonPadding,
        textStyle: _buttonText,
      ),
    );
  }
}
