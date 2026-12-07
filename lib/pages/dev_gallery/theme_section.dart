// DEV ONLY (S79): part of the dev component gallery. English strings here are exempt from l10n.
import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import 'gallery_section.dart';

/// Colour, status-colour, typography, spacing and radius samples from the active theme.
class ThemeSection extends StatelessWidget {
  const ThemeSection({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final swatches = <(String, Color, Color)>[
      ('primary', scheme.primary, scheme.onPrimary),
      ('secondary', scheme.secondary, scheme.onSecondary),
      ('tertiary', scheme.tertiary, scheme.onTertiary),
      ('error', scheme.error, scheme.onError),
      ('surface', scheme.surface, scheme.onSurface),
      (
        'surfaceContainerHighest',
        scheme.surfaceContainerHighest,
        scheme.onSurface,
      ),
      ('success', AppColors.success, AppColors.onSuccess),
      ('planned', AppColors.planned, AppColors.onSuccess),
      ('started', AppColors.started, AppColors.onSuccess),
      ('finished', AppColors.finished, AppColors.onSuccess),
    ];
    return GallerySection(
      title: 'Colours and typography',
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final (name, bg, fg) in swatches)
              Container(
                width: 132,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Text(name, style: TextStyle(color: fg)),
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
}
