/// Page backdrop behind a Scaffold body.
///
/// Painted (default): the gradient, panel and swooshes of `AppBackdropPainter`
/// under the child. Flat: the plain page colour, for screens that need a
/// plain background.
///
/// Ported from the referee app (`ref_backdrop.dart`, `c88b4dfc`). Scaffolds
/// inside a painted backdrop must use a transparent background.
library;

import 'package:flutter/material.dart';

import 'backdrop_painter.dart';
import 'component_tokens.dart';
import 'tokens.dart';

class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child, this.flat = false});

  final Widget child;

  /// True for the plain page colour instead of the painted backdrop.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    // Same tree shape in both modes: flipping [flat] must not remount the
    // child, which is the second Stack entry and keeps its element.
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: flat
              ? ColoredBox(color: AppColors.background(context))
              : _buildPainted(context),
        ),
        child,
      ],
    );
  }

  /// The painted layer; its RepaintBoundary keeps it out of the child's
  /// repaints.
  Widget _buildPainted(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: CustomPaint(
        painter: AppBackdropPainter(
          gradientTop: AppColors.backgroundTop(context),
          gradientBottom: AppColors.backgroundBottom(context),
          shapeColor: AppColors.backdropShape(context),
          shapeOpacity: isDark
              ? AppComponentTokens.backdropShapeOpacityDark
              : AppComponentTokens.backdropShapeOpacityLight,
          swooshColor: AppColors.backdropSwoosh(context),
          swooshOpacity: isDark
              ? AppComponentTokens.backdropSwooshOpacityDark
              : AppComponentTokens.backdropSwooshOpacityLight,
          swooshAltColor: AppColors.backdropSwooshAlt(context),
          swooshAltOpacity: isDark
              ? AppComponentTokens.backdropSwooshAltOpacityDark
              : AppComponentTokens.backdropSwooshAltOpacityLight,
        ),
      ),
    );
  }
}
