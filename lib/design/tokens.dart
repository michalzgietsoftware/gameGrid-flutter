import 'package:flutter/material.dart';

/// Design tokens: the only place where colour, spacing, radius and layout numbers live.
///
/// Placeholder values until the final brand design; restyle them here only.
abstract final class AppColors {
  /// Seed for `ColorScheme.fromSeed` (light and dark).
  static const Color seed = Color(0xFF3949AB);

  /// Match status colours, shared by the schedule, match and standings screens.
  static const Color planned = Color(0xFF1E88E5);
  static const Color started = Color(0xFFFB8C00);
  static const Color finished = Color(0xFF43A047);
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
}

/// Responsive layout limits in logical pixels.
abstract final class AppLayout {
  /// Maximum content width of `AppScaffold`, centred on wide screens.
  static const double maxContentWidth = 1100;

  /// Width from which a surface counts as "wide" (see `isWide`).
  static const double wideBreakpoint = 840;
}
