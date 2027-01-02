import 'package:flutter/material.dart';

import 'palette.dart';

/// Semantic colours. Context-aware accessors read the active theme brightness
/// (the palette values are in `palette.dart`, never written here). The
/// status and white constants are theme-independent.
abstract final class AppColors {
  static Color _pick(BuildContext context, Color light, Color dark) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  // Backgrounds and surfaces ------------------------------------------------

  /// Main page background (ThemeData.scaffoldBackgroundColor).
  static Color background(BuildContext context) =>
      _pick(context, AppPaletteLight.background, AppPaletteDark.background);

  /// Card and sheet surface.
  static Color surface(BuildContext context) =>
      _pick(context, AppPaletteLight.surface, AppPaletteDark.surface);

  /// Nested or subtle surface.
  static Color surfaceVariant(BuildContext context) => _pick(
    context,
    AppPaletteLight.surfaceVariant,
    AppPaletteDark.surfaceVariant,
  );

  /// Highest-level surface (overlays).
  static Color surfaceElevated(BuildContext context) => _pick(
    context,
    AppPaletteLight.surfaceElevated,
    AppPaletteDark.surfaceElevated,
  );

  // Borders and dividers ----------------------------------------------------

  /// Standard border (cards, app bar edge).
  static Color border(BuildContext context) =>
      _pick(context, AppPaletteLight.border, AppPaletteDark.border);

  /// Subtle divider, lighter than `border`.
  static Color divider(BuildContext context) =>
      _pick(context, AppPaletteLight.divider, AppPaletteDark.divider);

  /// Control outlines (3:1 on surface).
  static Color borderStrong(BuildContext context) =>
      _pick(context, AppPaletteLight.borderStrong, AppPaletteDark.borderStrong);

  // Text ----------------------------------------------------------------------

  static Color textPrimary(BuildContext context) =>
      _pick(context, AppPaletteLight.textPrimary, AppPaletteDark.textPrimary);

  static Color textSecondary(BuildContext context) => _pick(
    context,
    AppPaletteLight.textSecondary,
    AppPaletteDark.textSecondary,
  );

  static Color textTertiary(BuildContext context) =>
      _pick(context, AppPaletteLight.textTertiary, AppPaletteDark.textTertiary);

  /// Text on accent, success and other filled colours.
  static const Color textOnFill = AppPaletteFixed.white;

  /// Gold fill of FilledButton and the dark text on it (S162), the same in both themes.
  static const Color gold = AppPaletteFixed.gold;
  static const Color onGold = AppPaletteFixed.onGold;

  /// Tint of the Public chip (S167), the same in both themes; text on it is [onGold].
  static const Color goldTint = AppPaletteFixed.goldTint;

  // Accents -------------------------------------------------------------------

  /// Accent for text, links and marks.
  static Color accentPrimary(BuildContext context) => _pick(
    context,
    AppPaletteLight.accentPrimary,
    AppPaletteDark.accentPrimary,
  );

  /// Solid accent under white content (filled buttons, selected chips).
  static Color accentFill(BuildContext context) =>
      _pick(context, AppPaletteLight.accentFill, AppPaletteDark.accentFill);

  /// Secondary action colour.
  static Color accentSecondary(BuildContext context) => _pick(
    context,
    AppPaletteLight.accentSecondary,
    AppPaletteDark.accentSecondary,
  );

  // State ---------------------------------------------------------------------

  static Color stateActive(BuildContext context) =>
      _pick(context, AppPaletteLight.stateActive, AppPaletteDark.stateActive);

  static Color stateInactive(BuildContext context) => _pick(
    context,
    AppPaletteLight.stateInactive,
    AppPaletteDark.stateInactive,
  );

  static Color stateWarning(BuildContext context) =>
      _pick(context, AppPaletteLight.stateWarning, AppPaletteDark.stateWarning);

  static Color stateDisabled(BuildContext context) => _pick(
    context,
    AppPaletteLight.stateDisabled,
    AppPaletteDark.stateDisabled,
  );

  // Navigation ----------------------------------------------------------------

  /// Selected navigation item (text and icon).
  static Color navSelected(BuildContext context) =>
      _pick(context, AppPaletteLight.navSelected, AppPaletteDark.navSelected);

  /// Selected navigation indicator pill.
  static Color navSelectedTint(BuildContext context) => _pick(
    context,
    AppPaletteLight.navSelectedTint,
    AppPaletteDark.navSelectedTint,
  );

  // Backdrop (painted behind content screens, S80 slice B) --------------------

  static Color backgroundTop(BuildContext context) => _pick(
    context,
    AppPaletteLight.backgroundTop,
    AppPaletteDark.backgroundTop,
  );

  static Color backgroundBottom(BuildContext context) => _pick(
    context,
    AppPaletteLight.backgroundBottom,
    AppPaletteDark.backgroundBottom,
  );

  static Color backdropShape(BuildContext context) => _pick(
    context,
    AppPaletteLight.backdropShape,
    AppPaletteDark.backdropShape,
  );

  static Color backdropSwoosh(BuildContext context) => _pick(
    context,
    AppPaletteLight.backdropSwoosh,
    AppPaletteDark.backdropSwoosh,
  );

  static Color backdropSwooshAlt(BuildContext context) => _pick(
    context,
    AppPaletteLight.backdropSwooshAlt,
    AppPaletteDark.backdropSwooshAlt,
  );

  // Match status and success (theme-independent, see AppPaletteFixed) -------

  static const Color planned = AppPaletteFixed.planned;
  static const Color started = AppPaletteFixed.started;
  static const Color finished = AppPaletteFixed.finished;

  /// Success snackbar background.
  static const Color success = AppPaletteFixed.success;

  /// Text on the success background.
  static const Color onSuccess = AppPaletteFixed.white;
}

/// Spacing scale in logical pixels.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;

  /// Horizontal page gutter used by `AppScaffold` on every width.
  static const double gutter = md;
}

/// Corner radii in logical pixels.
abstract final class AppRadius {
  static const double sm = 4;
  static const double md = 8;
  static const double lg = 16;

  /// Sheet top corners.
  static const double xl = 24;

  /// Pills and circles.
  static const double full = 9999;
}

/// Responsive layout limits in logical pixels.
abstract final class AppLayout {
  /// Maximum content width of `AppScaffold`, centred on wide screens.
  static const double maxContentWidth = 1100;

  /// Width from which a surface counts as "wide" (see `isWide`).
  static const double wideBreakpoint = 840;

  /// Icon size of the feedback views (`ErrorView`, `EmptyView`).
  static const double feedbackIconSize = 48;

  /// Height of one placeholder row in the `LoadingView` skeleton.
  static const double skeletonRowHeight = 56;

  /// Default edge length of `AppLogo` (square).
  static const double logoSize = 32;
}
