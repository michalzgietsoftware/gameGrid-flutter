import 'package:flutter/material.dart';

import '../design/component_tokens.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';
import '../models/league.dart';

/// Pill with the league status label (S19). The status colour is a dot; the label is primary text,
/// so the status is readable without colour and the text keeps its contrast on every surface.
///
/// Screen readers get one node with the label text.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});

  final LeagueStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (label, color) = switch (status) {
      LeagueStatus.planned => (l10n.statusPlanned, AppColors.planned),
      LeagueStatus.started => (l10n.statusStarted, AppColors.started),
      LeagueStatus.finished => (l10n.statusFinished, AppColors.finished),
    };
    final theme = Theme.of(context);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant(context),
          border: Border.all(color: AppColors.border(context)),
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
              DecoratedBox(
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: const SizedBox(width: 8, height: 8),
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textPrimary(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
