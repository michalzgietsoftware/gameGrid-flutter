// DEV ONLY (S79): part of the dev component gallery. English strings here are exempt from l10n.
import 'package:flutter/material.dart';

import '../../design/palette.dart';
import '../../design/tokens.dart';
import 'gallery_section.dart';

/// Colour, status-colour, typography, spacing and radius samples from the active theme,
/// plus the Flat/Painted backdrop toggle driving [backdropFlat] (owned by the gallery page).
class ThemeSection extends StatelessWidget {
  const ThemeSection({super.key, required this.backdropFlat});

  /// True shows the flat page colour behind the gallery, false the painted backdrop.
  final ValueNotifier<bool> backdropFlat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final swatches = <(String, Color)>[
      ('background', AppColors.background(context)),
      ('surface', AppColors.surface(context)),
      ('surfaceVariant', AppColors.surfaceVariant(context)),
      ('border', AppColors.border(context)),
      ('borderStrong', AppColors.borderStrong(context)),
      ('textPrimary', AppColors.textPrimary(context)),
      ('textSecondary', AppColors.textSecondary(context)),
      ('textTertiary', AppColors.textTertiary(context)),
      ('accentPrimary', AppColors.accentPrimary(context)),
      ('accentFill', AppColors.accentFill(context)),
      ('accentSecondary', AppColors.accentSecondary(context)),
      ('navSelected', AppColors.navSelected(context)),
      ('stateActive', AppColors.stateActive(context)),
      ('stateInactive', AppColors.stateInactive(context)),
      ('stateWarning', AppColors.stateWarning(context)),
      ('stateDisabled', AppColors.stateDisabled(context)),
      ('backgroundTop', AppColors.backgroundTop(context)),
      ('backgroundBottom', AppColors.backgroundBottom(context)),
      ('success', AppColors.success),
      ('planned', AppColors.planned),
      ('started', AppColors.started),
      ('finished', AppColors.finished),
    ];
    return GallerySection(
      title: 'Colours and typography',
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: backdropFlat,
          builder: (context, flat, _) => SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Painted')),
              ButtonSegment(value: true, label: Text('Flat')),
            ],
            selected: {flat},
            onSelectionChanged: (selection) =>
                backdropFlat.value = selection.first,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final (name, bg) in swatches)
              Container(
                width: 132,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: bg,
                  border: Border.all(color: AppColors.border(context)),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Text(name, style: TextStyle(color: _labelOn(bg))),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Text('titleLarge sample', style: text.titleLarge),
        Text('titleMedium sample', style: text.titleMedium),
        Text('bodyLarge sample', style: text.bodyLarge),
        Text('bodyMedium sample', style: text.bodyMedium),
        Text('labelLarge sample', style: text.labelLarge),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final size in [
              AppSpacing.xs,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xl,
            ])
              Container(width: size, height: size, color: scheme.primary),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        const Text('Spacing scale: xs 4, sm 8, md 16, lg 24, xl 32'),
      ],
    );
  }

  /// Black on light swatches, white on dark ones (the palette's own fixed pair).
  static Color _labelOn(Color bg) {
    return ThemeData.estimateBrightnessForColor(bg) == Brightness.dark
        ? AppPaletteFixed.white
        : AppPaletteFixed.black;
  }
}
