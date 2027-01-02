import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import '../../domain/start_readiness.dart';
import '../../l10n/generated/app_localizations.dart';

/// Muted info box in the league header while a PLANNED league waits for its start conditions (S132):
/// the date has come, but the league lacks teams or a schedule. Not an error, so no error colour.
/// The page builds it only when [StartReadiness.isWaiting] and the team and match data are loaded.
class StartReadinessNotice extends StatelessWidget {
  const StartReadinessNotice({super.key, required this.readiness});

  final StartReadiness readiness;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: scheme.onSurfaceVariant),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.startNoticeTitle(readiness.minTeams),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          // The two facts share a line when they fit (S166).
          Wrap(
            spacing: AppSpacing.md,
            children: [
              Text(
                l10n.startNoticeTeams(readiness.teamCount, readiness.minTeams),
                style: theme.textTheme.bodySmall,
              ),
              Text(
                readiness.hasSchedule
                    ? l10n.startNoticeScheduleReady
                    : l10n.startNoticeScheduleMissing,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
