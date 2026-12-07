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

  /// Success snackbar background and its text colour. `success` is a darker green than
  /// `finished` so that white text meets WCAG AA (4.5:1) in both light and dark mode.
  static const Color success = Color(0xFF2E7D32);
  static const Color onSuccess = Color(0xFFFFFFFF);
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

  /// Icon size of the feedback views (`ErrorView`, `EmptyView`).
  static const double feedbackIconSize = 48;

  /// Height of one placeholder row in the `LoadingView` skeleton.
  static const double skeletonRowHeight = 56;

  /// Default edge length of `AppLogo` (square).
  static const double logoSize = 32;
}
