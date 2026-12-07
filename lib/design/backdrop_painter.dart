/// Backdrop painter: vertical gradient, one tilted translucent panel and two
/// swooshes in the bottom-right corner.
///
/// Ported from the referee app (`ref_backdrop_painter.dart`, `c88b4dfc`).
/// Geometry is given as fractions of the paint size, so the same backdrop
/// scales to any window (portrait, landscape, tablet). Proportions follow the
/// Phase 0 mock of the referee app.
library;

import 'package:flutter/material.dart';

/// Paints the backdrop of `AppBackdrop`. Colours and opacities are passed in;
/// the widget resolves them from `AppColors` and `AppComponentTokens`.
class AppBackdropPainter extends CustomPainter {
  const AppBackdropPainter({
    required this.gradientTop,
    required this.gradientBottom,
    required this.shapeColor,
    required this.shapeOpacity,
    required this.swooshColor,
    required this.swooshOpacity,
    required this.swooshAltColor,
    required this.swooshAltOpacity,
  });

  final Color gradientTop;
  final Color gradientBottom;
  final Color shapeColor;
  final double shapeOpacity;
  final Color swooshColor;
  final double swooshOpacity;
  final Color swooshAltColor;
  final double swooshAltOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [gradientTop, gradientBottom],
        ).createShader(rect),
    );

    // Tilted panel, bleeding off the left and bottom edges.
    final panel = Path()
      ..moveTo(-w * 0.07, h * 0.25)
      ..lineTo(w * 0.63, h * 0.16)
      ..lineTo(w * 0.83, h * 1.03)
      ..lineTo(w * 0.07, h * 1.03)
      ..close();
    canvas.drawPath(
      panel,
      Paint()..color = shapeColor.withValues(alpha: shapeOpacity),
    );

    // Front swoosh, bottom-right corner.
    final swoosh = Path()
      ..moveTo(w, h * 0.7)
      ..cubicTo(w * 0.83, h * 0.88, w * 0.53, h * 0.97, w * 0.3, h)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      swoosh,
      Paint()..color = swooshColor.withValues(alpha: swooshOpacity),
    );

    // Back swoosh, drawn over the front one as in the mock.
    final swooshAlt = Path()
      ..moveTo(w, h * 0.78)
      ..cubicTo(w * 0.85, h * 0.92, w * 0.63, h * 0.98, w * 0.47, h)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      swooshAlt,
      Paint()..color = swooshAltColor.withValues(alpha: swooshAltOpacity),
    );
  }

  /// Repaints only when a colour or opacity changed (both follow the theme
  /// brightness), never because the child of `AppBackdrop` rebuilt.
  @override
  bool shouldRepaint(AppBackdropPainter oldDelegate) {
    return gradientTop != oldDelegate.gradientTop ||
        gradientBottom != oldDelegate.gradientBottom ||
        shapeColor != oldDelegate.shapeColor ||
        shapeOpacity != oldDelegate.shapeOpacity ||
        swooshColor != oldDelegate.swooshColor ||
        swooshOpacity != oldDelegate.swooshOpacity ||
        swooshAltColor != oldDelegate.swooshAltColor ||
        swooshAltOpacity != oldDelegate.swooshAltOpacity;
  }
}
