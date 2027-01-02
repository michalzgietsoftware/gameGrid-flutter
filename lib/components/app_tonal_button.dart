import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Tonal button (S162, S167): blue (accentFill, white text) while every other FilledButton is gold.
///
/// Flutter has no theme slot for `FilledButton.tonal`: it reads the FilledButton theme, which is
/// gold. This component sets the blue style once, so call sites no longer pass a style. With
/// [icon] it is `FilledButton.tonalIcon`.
class AppTonalButton extends StatelessWidget {
  const AppTonalButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    this.minimumSize,
  });

  /// Null disables the button.
  final VoidCallback? onPressed;

  /// The button text.
  final Widget label;

  /// Optional leading icon.
  final Widget? icon;

  /// Optional minimum size, for example a 48 dp tall target.
  final Size? minimumSize;

  @override
  Widget build(BuildContext context) {
    final style = FilledButton.styleFrom(
      backgroundColor: AppColors.accentFill(context),
      foregroundColor: AppColors.textOnFill,
      disabledBackgroundColor: AppColors.border(context),
      disabledForegroundColor: AppColors.textTertiary(context),
      minimumSize: minimumSize,
    );
    final icon = this.icon;
    return icon == null
        ? FilledButton.tonal(onPressed: onPressed, style: style, child: label)
        : FilledButton.tonalIcon(
            onPressed: onPressed,
            style: style,
            icon: icon,
            label: label,
          );
  }
}
