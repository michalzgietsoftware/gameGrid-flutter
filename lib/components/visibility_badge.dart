import 'package:flutter/material.dart';

import '../design/component_tokens.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';

/// Pill showing whether a league is public (globe icon) or private (lock icon) (S87).
///
/// Public is a gold tint, Private a neutral chip (S167).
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
    final label = isPublic
        ? l10n.leagueVisibilityPublic
        : l10n.leagueVisibilityPrivate;
    final background = isPublic
        ? AppColors.goldTint
        : AppColors.surfaceVariant(context);
    final foreground = isPublic
        ? AppColors.onGold
        : AppColors.textSecondary(context);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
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
                color: foreground,
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: foreground,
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
