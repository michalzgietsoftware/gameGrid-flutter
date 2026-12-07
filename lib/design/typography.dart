import 'package:flutter/material.dart';

/// Bundled Roboto text styles (see `assets/fonts/README.md`). The font is
/// never fetched from the network.
abstract final class AppTypography {
  /// Family name registered in `pubspec.yaml`.
  static const String family = 'Roboto';

  /// A Roboto TextStyle with the given overrides.
  static TextStyle style({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: family,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
    );
  }

  /// Full Roboto text theme. `primary` colours the headings and the body
  /// text; `secondary` colours the body medium, label and small styles.
  static TextTheme textTheme({
    required Color primary,
    required Color secondary,
  }) {
    TextStyle s(double size, FontWeight weight, [Color? color]) {
      return style(fontSize: size, fontWeight: weight, color: color ?? primary);
    }

    return TextTheme(
      displayLarge: s(28, FontWeight.w300),
      displayMedium: s(24, FontWeight.w400),
      displaySmall: s(20, FontWeight.w400),
      headlineLarge: s(22, FontWeight.w500),
      headlineMedium: s(20, FontWeight.w500),
      headlineSmall: s(18, FontWeight.w500),
      titleLarge: s(20, FontWeight.w500),
      titleMedium: s(16, FontWeight.w500),
      titleSmall: s(14, FontWeight.w500),
      bodyLarge: s(16, FontWeight.w400),
      bodyMedium: s(14, FontWeight.w400, secondary),
      bodySmall: s(12, FontWeight.w400, secondary),
      labelLarge: s(14, FontWeight.w500, secondary),
      labelMedium: s(12, FontWeight.w500, secondary),
      labelSmall: s(11, FontWeight.w500, secondary),
    );
  }
}
