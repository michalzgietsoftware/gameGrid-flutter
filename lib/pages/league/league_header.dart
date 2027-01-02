import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../components/status_badge.dart';
import '../../components/visibility_badge.dart';
import '../../design/tokens.dart';
import '../../domain/start_readiness.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league.dart';
import 'start_readiness_notice.dart';

/// Header of the league page (S21, SCR-LEAGUE header): name and status badge on one line, then one
/// compact wrapping line with season, visibility badge and dates (S166).
///
/// [showLifecycle] (flag `league.lifecycle`) adds the status badge, the start date and, for a finished
/// league, the finish date. "Created" is always shown. The visibility badge (S87) is always shown;
/// [onVisibilityChanged] (owner only) adds the public switch under the meta line, disabled while
/// [visibilityBusy]. Null leaves the switch out (the public page). [shareSection] (S115, owner only)
/// is placed under the switch: the Share button or the private hint; null builds nothing.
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
    final wide = MediaQuery.sizeOf(context).width >= AppLayout.wideBreakpoint;
    final created = Text(
      l10n.leagueCreated(date(league.createdAt)),
      style: theme.textTheme.bodySmall,
    );
    final finishedText = showLifecycle && finishedAt != null
        ? Text(
            l10n.leagueFinished(date(finishedAt)),
            style: theme.textTheme.bodySmall,
          )
        : null;
    // The start date with its edit icon; [compact] shrinks the icon to 40 dp on a wide screen.
    Widget startDate({required bool compact}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            l10n.leagueStartDate(date(league.startDate)),
            style: theme.textTheme.bodySmall,
          ),
        ),
        if (onEditStartDate != null)
          IconButton(
            tooltip: l10n.leagueStartDateEdit,
            icon: const Icon(Icons.edit_calendar_outlined),
            visualDensity: compact ? VisualDensity.compact : null,
            onPressed: onEditStartDate,
          ),
      ],
    );
    final visibilitySwitch = onVisibilityChanged == null
        ? null
        : SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(l10n.leagueVisibilityToggleLabel),
            subtitle: Text(
              l10n.leagueVisibilityToggleHint,
              maxLines: wide ? 1 : 2,
              overflow: TextOverflow.ellipsis,
            ),
            value: league.isPublic,
            onChanged: visibilityBusy ? null : onVisibilityChanged,
          );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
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
          // Compact meta (S166). Wide: one wrapping line with season, visibility and every date.
          // Narrow: season and visibility, the start date, then the created and finished dates, each
          // on its own short line.
          if (wide)
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(league.seasonName, style: theme.textTheme.bodyMedium),
                VisibilityBadge(isPublic: league.isPublic),
                if (showLifecycle) startDate(compact: true),
                created,
                ?finishedText,
              ],
            )
          else ...[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(league.seasonName, style: theme.textTheme.bodyMedium),
                VisibilityBadge(isPublic: league.isPublic),
              ],
            ),
            if (showLifecycle) startDate(compact: false),
            Wrap(spacing: AppSpacing.sm, children: [created, ?finishedText]),
          ],
          if (showLifecycle &&
              startReadiness != null &&
              startReadiness!.isWaiting) ...[
            const SizedBox(height: AppSpacing.xs),
            StartReadinessNotice(readiness: startReadiness!),
            const SizedBox(height: AppSpacing.xs),
          ],
          // Wide: the switch and the share control share one row (S166).
          if (wide && visibilitySwitch != null && shareSection != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Row(
                children: [
                  Expanded(flex: 2, child: visibilitySwitch),
                  const SizedBox(width: AppSpacing.md),
                  Flexible(child: shareSection!),
                ],
              ),
            )
          else ...[
            ?visibilitySwitch,
            if (shareSection != null) ...[
              const SizedBox(height: AppSpacing.xs),
              // Keeps the share row apart from the pinned tab bar below the header.
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: shareSection!,
              ),
            ],
          ],
        ],
      ),
    );
  }
}
