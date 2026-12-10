import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';

/// Loading state: a centred spinner, or a skeleton list when [skeleton] is true.
///
/// Announced to screen readers with the localised `commonLoading` label.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.skeleton = false, this.rowCount = 3});

  /// Shows placeholder rows instead of a spinner (for list screens).
  final bool skeleton;

  /// Number of placeholder rows in the skeleton variant.
  final int rowCount;

  @override
  Widget build(BuildContext context) {
    final label = AppLocalizations.of(context).commonLoading;
    if (skeleton) {
      final color = Theme.of(context).colorScheme.surfaceContainerHighest;
      return Semantics(
        label: label,
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              children: [
                for (var i = 0; i < rowCount; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpacing.sm),
                  Container(
                    height: AppLayout.skeletonRowHeight,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    return Center(child: CircularProgressIndicator(semanticsLabel: label));
  }
}
