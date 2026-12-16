import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../components/status_badge.dart';
import '../../components/visibility_badge.dart';
import '../../design/tokens.dart';
import '../../domain/start_readiness.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league.dart';
import 'start_readiness_notice.dart';

/// Header of the league page (S21, SCR-LEAGUE header): name, status badge, season and dates.
///
/// [showLifecycle] (flag `league.lifecycle`) adds the status badge, the start date and, for a finished
/// league, the finish date. "Created" is always shown. The visibility badge (S87) is always shown;
/// [onVisibilityChanged] (owner only) adds the public switch under the dates, disabled while
/// [visibilityBusy]. Null leaves the switch out (the public page). [shareSection] (S115, owner only)
/// is placed under the switch: the copy link button or the private hint; null builds nothing.
///
/// With lifecycle, [onEditStartDate] (S132) adds an edit icon beside the start date; null hides it.
/// [startReadiness] (S132) adds the waiting notice while it says the league is waiting; null shows none.
class LeagueHeader extends StatelessWidget {
  const LeagueHeader({
    super.key,
    required this.league,
    required this.showLifecycle,
    this.onVisibilityChanged,
    this.visibilityBusy = false,
    this.shareSection,
    this.onEditStartDate,
    this.startReadiness,
  });

  final League league;
  final bool showLifecycle;
  final ValueChanged<bool>? onVisibilityChanged;
  final bool visibilityBusy;
  final Widget? shareSection;
  final VoidCallback? onEditStartDate;
  final StartReadiness? startReadiness;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    String date(DateTime value) =>
        DateFormat.yMMMd(locale).format(value.toLocal());
    final finishedAt = league.finishedAt;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    league.name,
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
              ),
              if (showLifecycle) ...[
                const SizedBox(width: AppSpacing.sm),
                StatusBadge(league.status),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(league.seasonName, style: theme.textTheme.bodyLarge),
          const SizedBox(height: AppSpacing.xs),
          VisibilityBadge(isPublic: league.isPublic),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.leagueCreated(date(league.createdAt)),
            style: theme.textTheme.bodySmall,
          ),
          if (showLifecycle) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.leagueStartDate(date(league.startDate)),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (onEditStartDate != null)
                  IconButton(
                    tooltip: l10n.leagueStartDateEdit,
                    icon: const Icon(Icons.edit_calendar_outlined),
                    onPressed: onEditStartDate,
                  ),
              ],
            ),
            if (startReadiness != null && startReadiness!.isWaiting) ...[
              const SizedBox(height: AppSpacing.xs),
              StartReadinessNotice(readiness: startReadiness!),
              const SizedBox(height: AppSpacing.xs),
            ],
            if (finishedAt != null)
              Text(
                l10n.leagueFinished(date(finishedAt)),
                style: theme.textTheme.bodySmall,
              ),
          ],
          if (onVisibilityChanged != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.leagueVisibilityToggleLabel),
              subtitle: Text(l10n.leagueVisibilityToggleHint),
              value: league.isPublic,
              onChanged: visibilityBusy ? null : onVisibilityChanged,
            ),
          if (shareSection != null) ...[
            const SizedBox(height: AppSpacing.sm),
            // Keeps the share row apart from the pinned tab bar below the header.
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: shareSection!,
            ),
          ],
        ],
      ),
    );
  }
}
