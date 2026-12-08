import 'package:flutter/material.dart';

import '../design/component_tokens.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';

/// Pill showing whether a league is public (globe icon) or private (lock icon) (S87).
///
/// One semantics node with the text, so screen readers read "Public" or "Private" once.
/// Icon size inside the pill; the text sets the height.
const double _iconSize = 16;

class VisibilityBadge extends StatelessWidget {
  const VisibilityBadge({super.key, required this.isPublic});

  final bool isPublic;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = isPublic
        ? l10n.leagueVisibilityPublic
        : l10n.leagueVisibilityPrivate;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(AppComponentTokens.chipRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isPublic ? Icons.public : Icons.lock_outline,
                size: _iconSize,
                color: scheme.onSecondaryContainer,
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSecondaryContainer,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
