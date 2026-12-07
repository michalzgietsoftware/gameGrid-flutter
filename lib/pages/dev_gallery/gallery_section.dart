// DEV ONLY (S79): part of the dev component gallery. English strings in lib/pages/dev_gallery*
// are exempt from l10n by owner decision; they are never shown outside the local environment.
import 'package:flutter/material.dart';

import '../../design/tokens.dart';

/// Titled block of the gallery. Children are laid out in a column.
class GallerySection extends StatelessWidget {
  const GallerySection({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        ...children,
        const SizedBox(height: AppSpacing.lg),
      ],
    );
  }
}
