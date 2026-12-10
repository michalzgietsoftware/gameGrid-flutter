import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/design/tokens.dart';

/// WCAG contrast ratio between two opaque colours (1.0 to 21.0).
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('success snackbar text meets WCAG AA (4.5:1) for normal text', () {
    expect(
      _contrast(AppColors.success, AppColors.onSuccess),
      greaterThanOrEqualTo(4.5),
    );
  });

  for (final entry in {
    'light': AppTheme.light(),
    'dark': AppTheme.dark(),
  }.entries) {
    test('error snackbar colours meet WCAG AA in ${entry.key} theme', () {
      final scheme = entry.value.colorScheme;
      expect(
        _contrast(scheme.error, scheme.onError),
        greaterThanOrEqualTo(4.5),
      );
    });
  }
}
