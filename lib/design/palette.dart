/// Raw colour palette: the ONE place where hex values live in the app.
///
/// Provenance: copied once from the referee app (`refereeApp` v0.6.0, commit
/// `c88b4dfc`, `lib/design/tokens/ref_palette.dart` and `ref_colors.dart`).
/// No runtime link or sync with the referee repo; a later palette change is a
/// new spec. Referee-only entries (`endingFill`) are not copied.
///
/// Values are checked by test/design/palette_test.dart (literal table and
/// WCAG contrast). `tokens.dart` exposes them through `AppColors`; widgets and
/// the themes never write hex literals of their own.
library;

import 'package:flutter/material.dart';

/// Light theme palette.
abstract final class AppPaletteLight {
  static const Color background = Color(0xFFECEFF4);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF6F8FB);
  static const Color surfaceElevated = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFDDE2EA);
  static const Color borderStrong = Color(0xFF7D8794);
  static const Color divider = Color(0xFFEEF1F5);

  static const Color textPrimary = Color(0xFF0F1722);
  static const Color textSecondary = Color(0xFF4B5565);
  static const Color textTertiary = Color(0xFF5F6B7D);

  /// Accent for text and marks.
  static const Color accentPrimary = Color(0xFF0A56B8);

  /// Solid accent under white content (buttons, filled chips).
  static const Color accentFill = Color(0xFF0B5FC9);

  /// Grey secondary action colour (ColorScheme.secondary).
  static const Color accentSecondary = Color(0xFF757575);

  static const Color stateActive = Color(0xFF1B6E2E);
  static const Color stateInactive = Color(0xFFC62828);
  static const Color stateWarning = Color(0xFFA35200);
  static const Color stateDisabled = Color(0xFF98A1AD);

  /// Backdrop gradient, top stop.
  static const Color backgroundTop = Color(0xFFEAF0FB);

  /// Backdrop gradient, bottom stop.
  static const Color backgroundBottom = Color(0xFFD3E0F5);

  /// Backdrop decorative tilted panel (opacity in `AppComponentTokens`).
  static const Color backdropShape = Color(0xFF1F55D6);

  /// Backdrop swoosh, front layer.
  static const Color backdropSwoosh = Color(0xFF3B4CFF);

  /// Backdrop swoosh, back layer.
  static const Color backdropSwooshAlt = Color(0xFF1F55D6);

  /// Selected navigation item (text and icon).
  static const Color navSelected = Color(0xFF0A56B8);

  /// Selected navigation indicator pill (blue at 12%).
  static const Color navSelectedTint = Color(0x1F0B5FC9);
}

/// Dark theme palette.
abstract final class AppPaletteDark {
  static const Color background = Color(0xFF0F1217);
  static const Color surface = Color(0xFF181C23);
  static const Color surfaceVariant = Color(0xFF1F242C);
  static const Color surfaceElevated = Color(0xFF232831);
  static const Color border = Color(0xFF2C323C);
  static const Color borderStrong = Color(0xFF6B7686);
  static const Color divider = Color(0xFF232831);

  static const Color textPrimary = Color(0xFFF5F7FA);
  static const Color textSecondary = Color(0xFFAAB3C0);
  static const Color textTertiary = Color(0xFF8892A0);

  /// Accent for text and marks.
  static const Color accentPrimary = Color(0xFF5AA9FF);

  /// Solid accent under white content (buttons, filled chips).
  static const Color accentFill = Color(0xFF0B5FC9);

  /// Light grey secondary action colour (ColorScheme.secondary).
  static const Color accentSecondary = Color(0xFFBDBDBD);

  static const Color stateActive = Color(0xFF5FD07A);
  static const Color stateInactive = Color(0xFFFF7B78);
  static const Color stateWarning = Color(0xFFFFB74D);
  static const Color stateDisabled = Color(0xFF4A5260);

  /// Backdrop gradient, top stop.
  static const Color backgroundTop = Color(0xFF0B2A6B);

  /// Backdrop gradient, bottom stop.
  static const Color backgroundBottom = Color(0xFF06143A);

  /// Backdrop decorative tilted panel (opacity in `AppComponentTokens`).
  static const Color backdropShape = Color(0xFFFFFFFF);

  /// Backdrop swoosh, front layer.
  static const Color backdropSwoosh = Color(0xFF3B4CFF);

  /// Backdrop swoosh, back layer.
  static const Color backdropSwooshAlt = Color(0xFF0F1F55);

  /// Selected navigation item (text and icon), amber on navy.
  static const Color navSelected = Color(0xFFFFB300);

  /// Selected navigation indicator pill (amber at 16%).
  static const Color navSelectedTint = Color(0x29FFB300);
}

/// Theme-independent colours: match status and the fixed text colours on
/// filled surfaces.
///
/// Status colours are one value for both themes (existing callers use them
/// without a BuildContext). Each one keeps at least 3:1 against both the
/// light and the dark `surface`. `started` was darkened from `#FB8C00`
/// (2.4:1 on white) to meet that rule; see the S80 Backtrack.
abstract final class AppPaletteFixed {
  static const Color planned = Color(0xFF1E88E5);
  static const Color started = Color(0xFFB85C00);
  static const Color finished = Color(0xFF43A047);

  /// Success snackbar background. Darker than `finished` so white text
  /// meets 4.5:1.
  static const Color success = Color(0xFF2E7D32);

  /// Text and icons on filled accents and on `success`.
  static const Color white = Color(0xFFFFFFFF);

  /// Brand amber (the dark `navSelected`): fill of every FilledButton, one value for both themes (S162).
  static const Color gold = Color(0xFFFFB300);

  /// Near-black text on [gold]; at least 4.5:1 in both themes (S162).
  static const Color onGold = Color(0xFF1A1200);

  /// Light amber tint behind the Public chip (S167); [onGold] text on it is at least 4.5:1.
  static const Color goldTint = Color(0xFFFFE3A3);

  /// Text on a light secondary fill (dark theme ColorScheme.onSecondary).
  static const Color black = Color(0xFF000000);
}
