import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/design/palette.dart';

/// WCAG 2.1 contrast ratio between two opaque colours (1.0 to 21.0).
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Shared tokens as they are in the referee app at commit c88b4dfc
/// (`lib/design/tokens/ref_palette.dart`). A later intentional change must
/// update this table on purpose.
const _lightReferee = <String, Color>{
  'background': Color(0xFFECEFF4),
  'surface': Color(0xFFFFFFFF),
  'surfaceVariant': Color(0xFFF6F8FB),
  'surfaceElevated': Color(0xFFFFFFFF),
  'border': Color(0xFFDDE2EA),
  'borderStrong': Color(0xFF7D8794),
  'divider': Color(0xFFEEF1F5),
  'textPrimary': Color(0xFF0F1722),
  'textSecondary': Color(0xFF4B5565),
  'textTertiary': Color(0xFF5F6B7D),
  'accentPrimary': Color(0xFF0A56B8),
  'accentFill': Color(0xFF0B5FC9),
  'stateActive': Color(0xFF1B6E2E),
  'stateInactive': Color(0xFFC62828),
  'stateWarning': Color(0xFFA35200),
  'stateDisabled': Color(0xFF98A1AD),
  'backgroundTop': Color(0xFFEAF0FB),
  'backgroundBottom': Color(0xFFD3E0F5),
  'backdropShape': Color(0xFF1F55D6),
  'backdropSwoosh': Color(0xFF3B4CFF),
  'backdropSwooshAlt': Color(0xFF1F55D6),
  'navSelected': Color(0xFF0A56B8),
  'navSelectedTint': Color(0x1F0B5FC9),
};

const _darkReferee = <String, Color>{
  'background': Color(0xFF0F1217),
  'surface': Color(0xFF181C23),
  'surfaceVariant': Color(0xFF1F242C),
  'surfaceElevated': Color(0xFF232831),
  'border': Color(0xFF2C323C),
  'borderStrong': Color(0xFF6B7686),
  'divider': Color(0xFF232831),
  'textPrimary': Color(0xFFF5F7FA),
  'textSecondary': Color(0xFFAAB3C0),
  'textTertiary': Color(0xFF8892A0),
  'accentPrimary': Color(0xFF5AA9FF),
  'accentFill': Color(0xFF0B5FC9),
  'stateActive': Color(0xFF5FD07A),
  'stateInactive': Color(0xFFFF7B78),
  'stateWarning': Color(0xFFFFB74D),
  'stateDisabled': Color(0xFF4A5260),
  'backgroundTop': Color(0xFF0B2A6B),
  'backgroundBottom': Color(0xFF06143A),
  'backdropShape': Color(0xFFFFFFFF),
  'backdropSwoosh': Color(0xFF3B4CFF),
  'backdropSwooshAlt': Color(0xFF0F1F55),
  'navSelected': Color(0xFFFFB300),
  'navSelectedTint': Color(0x29FFB300),
};

/// Accessor per shared token, so one table drives both palettes.
Map<String, Color> _light() => {
  'background': AppPaletteLight.background,
  'surface': AppPaletteLight.surface,
  'surfaceVariant': AppPaletteLight.surfaceVariant,
  'surfaceElevated': AppPaletteLight.surfaceElevated,
  'border': AppPaletteLight.border,
  'borderStrong': AppPaletteLight.borderStrong,
  'divider': AppPaletteLight.divider,
  'textPrimary': AppPaletteLight.textPrimary,
  'textSecondary': AppPaletteLight.textSecondary,
  'textTertiary': AppPaletteLight.textTertiary,
  'accentPrimary': AppPaletteLight.accentPrimary,
  'accentFill': AppPaletteLight.accentFill,
  'stateActive': AppPaletteLight.stateActive,
  'stateInactive': AppPaletteLight.stateInactive,
  'stateWarning': AppPaletteLight.stateWarning,
  'stateDisabled': AppPaletteLight.stateDisabled,
  'backgroundTop': AppPaletteLight.backgroundTop,
  'backgroundBottom': AppPaletteLight.backgroundBottom,
  'backdropShape': AppPaletteLight.backdropShape,
  'backdropSwoosh': AppPaletteLight.backdropSwoosh,
  'backdropSwooshAlt': AppPaletteLight.backdropSwooshAlt,
  'navSelected': AppPaletteLight.navSelected,
  'navSelectedTint': AppPaletteLight.navSelectedTint,
};

Map<String, Color> _dark() => {
  'background': AppPaletteDark.background,
  'surface': AppPaletteDark.surface,
  'surfaceVariant': AppPaletteDark.surfaceVariant,
  'surfaceElevated': AppPaletteDark.surfaceElevated,
  'border': AppPaletteDark.border,
  'borderStrong': AppPaletteDark.borderStrong,
  'divider': AppPaletteDark.divider,
  'textPrimary': AppPaletteDark.textPrimary,
  'textSecondary': AppPaletteDark.textSecondary,
  'textTertiary': AppPaletteDark.textTertiary,
  'accentPrimary': AppPaletteDark.accentPrimary,
  'accentFill': AppPaletteDark.accentFill,
  'stateActive': AppPaletteDark.stateActive,
  'stateInactive': AppPaletteDark.stateInactive,
  'stateWarning': AppPaletteDark.stateWarning,
  'stateDisabled': AppPaletteDark.stateDisabled,
  'backgroundTop': AppPaletteDark.backgroundTop,
  'backgroundBottom': AppPaletteDark.backgroundBottom,
  'backdropShape': AppPaletteDark.backdropShape,
  'backdropSwoosh': AppPaletteDark.backdropSwoosh,
  'backdropSwooshAlt': AppPaletteDark.backdropSwooshAlt,
  'navSelected': AppPaletteDark.navSelected,
  'navSelectedTint': AppPaletteDark.navSelectedTint,
};

void main() {
  group('palette values equal the referee app at c88b4dfc', () {
    test('light palette has every shared token with the referee value', () {
      expect(_light().keys, unorderedEquals(_lightReferee.keys));
      _lightReferee.forEach((name, value) {
        expect(_light()[name], value, reason: 'light $name');
      });
    });

    test('dark palette has every shared token with the referee value', () {
      expect(_dark().keys, unorderedEquals(_darkReferee.keys));
      _darkReferee.forEach((name, value) {
        expect(_dark()[name], value, reason: 'dark $name');
      });
    });

    test('the one intentional change: started is #B85C00 (contrast)', () {
      // Was #FB8C00 in the placeholder theme (2.4:1 on white); see S80 Backtrack.
      expect(AppPaletteFixed.started, const Color(0xFFB85C00));
    });

    test('status and success fixed colours', () {
      expect(AppPaletteFixed.planned, const Color(0xFF1E88E5));
      expect(AppPaletteFixed.finished, const Color(0xFF43A047));
      expect(AppPaletteFixed.success, const Color(0xFF2E7D32));
      expect(AppPaletteFixed.white, const Color(0xFFFFFFFF));
    });
  });

  group('contrast (WCAG AA)', () {
    for (final entry in {
      'light': (_light(), AppPaletteLight.surface),
      'dark': (_dark(), AppPaletteDark.surface),
    }.entries) {
      final (tokens, surface) = entry.value;
      final themeName = entry.key;

      test('$themeName: text on background and surface is at least 4.5:1', () {
        for (final text in ['textPrimary', 'textSecondary', 'textTertiary']) {
          for (final bg in [tokens['background']!, surface]) {
            expect(
              _contrast(tokens[text]!, bg),
              greaterThanOrEqualTo(4.5),
              reason: '$themeName $text on $bg',
            );
          }
        }
      });

      test('$themeName: borderStrong on surface is at least 3:1', () {
        expect(
          _contrast(tokens['borderStrong']!, surface),
          greaterThanOrEqualTo(3),
        );
      });

      test(
        '$themeName: planned, started and finished on surface are at least 3:1',
        () {
          for (final status in [
            AppPaletteFixed.planned,
            AppPaletteFixed.started,
            AppPaletteFixed.finished,
          ]) {
            expect(_contrast(status, surface), greaterThanOrEqualTo(3));
          }
        },
      );
    }

    test('white on accentFill and on success is at least 4.5:1', () {
      expect(
        _contrast(AppPaletteFixed.white, AppPaletteLight.accentFill),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(AppPaletteFixed.white, AppPaletteDark.accentFill),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(AppPaletteFixed.white, AppPaletteFixed.success),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('FilledButton theme is gold with onGold text in both themes', () {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final style = theme.filledButtonTheme.style!;
        expect(style.backgroundColor!.resolve({}), AppPaletteFixed.gold);
        expect(style.foregroundColor!.resolve({}), AppPaletteFixed.onGold);
      }
    });

    test(
      'visibility chips: onGold on goldTint, textSecondary on surfaceVariant',
      () {
        expect(
          _contrast(AppPaletteFixed.onGold, AppPaletteFixed.goldTint),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(
            AppPaletteLight.textSecondary,
            AppPaletteLight.surfaceVariant,
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(
            AppPaletteDark.textSecondary,
            AppPaletteDark.surfaceVariant,
          ),
          greaterThanOrEqualTo(4.5),
        );
      },
    );

    test(
      'selected admin row: textPrimary on surfaceVariant is at least 4.5:1',
      () {
        expect(
          _contrast(
            AppPaletteLight.textPrimary,
            AppPaletteLight.surfaceVariant,
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(AppPaletteDark.textPrimary, AppPaletteDark.surfaceVariant),
          greaterThanOrEqualTo(4.5),
        );
      },
    );

    test('onGold on gold is at least 4.5:1', () {
      expect(AppPaletteFixed.gold, const Color(0xFFFFB300));
      expect(
        _contrast(AppPaletteFixed.onGold, AppPaletteFixed.gold),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('accent text on surface is at least 4.5:1 in both themes', () {
      expect(
        _contrast(AppPaletteLight.accentPrimary, AppPaletteLight.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(AppPaletteDark.accentPrimary, AppPaletteDark.surface),
        greaterThanOrEqualTo(4.5),
      );
    });
  });
}
