import 'dart:ui' show Size;

import 'tokens.dart';

/// Component format: one set of sizes for cards, buttons, chips, dialogs,
/// sheets, list tiles, inputs and the navigation bar. Applied at theme level
/// (`theme_components.dart`) so widgets are right by default. Spacing and
/// radii reuse `AppSpacing` / `AppRadius`; colours live in `palette.dart`.
/// Ported from the referee app (`ref_component_tokens.dart`, `c88b4dfc`).
abstract final class AppComponentTokens {
  // Surfaces ------------------------------------------------------------------

  /// Cards, panels and dialogs.
  static const double surfaceRadius = AppRadius.lg;

  /// Sheet top corners.
  static const double sheetRadius = AppRadius.xl;

  /// Card, tile and input outline width.
  static const double outlineWidth = 1.0;

  /// Card padding.
  static const double cardPadding = AppSpacing.md;

  /// Gap between list rows and cards.
  static const double listGap = AppSpacing.md;

  /// Dialog corner radius.
  static const double dialogRadius = AppRadius.lg;

  /// Sheet drag handle, width x height.
  static const Size dragHandleSize = Size(32, 4);

  // Controls -----------------------------------------------------------------

  /// Buttons, text fields and segmented buttons.
  static const double controlRadius = AppRadius.md;

  /// Minimum control height (48 dp touch target).
  static const double controlMinHeight = 48;

  /// Horizontal padding inside buttons.
  static const double buttonHorizontalPadding = AppSpacing.md;

  /// Horizontal padding inside text fields.
  static const double inputHorizontalPadding = 12;

  /// Vertical padding inside buttons and text fields.
  static const double controlVerticalPadding = 12;

  /// Outlined (secondary) button border width.
  static const double outlineButtonWidth = 1.5;

  /// Chip visual height (inside a 48 dp hit box).
  static const double chipHeight = 40;

  /// Chip corner radius (pill).
  static const double chipRadius = AppRadius.full;

  /// Opacity of a referee avatar whose assignment is pending (S64, greyed out).
  static const double pendingOpacity = 0.5;

  /// Horizontal padding inside chips.
  static const double chipHorizontalPadding = AppSpacing.md;

  // Lists and icons -------------------------------------------------------------

  /// Minimum list tile height (56 dp).
  static const double listTileMinHeight = 56;

  /// Horizontal padding inside list tiles.
  static const double listTileHorizontalPadding = AppSpacing.md;

  /// Icon box edge (leading icon of list tiles).
  static const double iconBoxSize = 40;

  /// Icon box corner radius.
  static const double iconBoxRadius = AppRadius.md;

  /// Default icon size in themed components.
  static const double iconSize = 24;

  // Elevation -----------------------------------------------------------------

  /// Card elevation in the light theme (dark uses 0; the border carries it).
  static const double cardElevationLight = 2;

  /// Dialog elevation.
  static const double dialogElevation = 8;

  /// Floating action button elevation.
  static const double fabElevation = 4;

  // Navigation ----------------------------------------------------------------

  /// Navigation bar height.
  static const double navigationBarHeight = 64;

  // Backdrop opacity (painted by `AppBackdrop`; colours in `palette.dart`) ----

  /// Decorative tilted panel, light theme.
  static const double backdropShapeOpacityLight = 0.06;

  /// Decorative tilted panel, dark theme.
  static const double backdropShapeOpacityDark = 0.07;

  /// Front swoosh, light theme.
  static const double backdropSwooshOpacityLight = 0.22;

  /// Front swoosh, dark theme.
  static const double backdropSwooshOpacityDark = 0.85;

  /// Back swoosh, light theme.
  static const double backdropSwooshAltOpacityLight = 0.18;

  /// Back swoosh, dark theme.
  static const double backdropSwooshAltOpacityDark = 1.0;
}
