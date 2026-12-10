import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../components/status_badge.dart';
import '../../components/visibility_badge.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league_summary.dart';
import '../../router/routes.dart';

/// One league on the dashboard (S19, `LeagueCard`).
///
/// The text part is one button to `/leagues/<id>`; Enter and Space activate it too (InkWell).
/// [showLifecycle] (flag `league.lifecycle`) adds the status badge and the start date line. [actions]
/// (S23 delete and archive buttons) sit below the text, outside the InkWell, so a tap on them never
/// reaches the navigation tap. [onVisibilityChanged] (S87, owner only) adds the public switch to the
/// footer, also outside the InkWell; null leaves the switch out. [visibilityBusy] disables it.
class LeagueCard extends StatelessWidget {
  const LeagueCard({
    super.key,
    required this.league,
    required this.showLifecycle,
    this.actions = const [],
    this.onVisibilityChanged,
    this.visibilityBusy = false,
  });

  final LeagueSummary league;
  final bool showLifecycle;
  final List<Widget> actions;
  final ValueChanged<bool>? onVisibilityChanged;
  final bool visibilityBusy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final startDate = DateFormat.yMMMd(locale)
        .format(league.startDate.toLocal());
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(
              AppComponentTokens.surfaceRadius,
            ),
            onTap: () => context.go(Routes.leaguePath(league.id)),
            child: Padding(
              padding: const EdgeInsets.all(AppComponentTokens.cardPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          league.name,
                          style: theme.textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (showLifecycle) ...[
                        const SizedBox(width: AppSpacing.sm),
                        StatusBadge(league.status),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(league.seasonName, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: AppSpacing.xs),
                  VisibilityBadge(isPublic: league.isPublic),
                  if (showLifecycle) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      l10n.dashboardStarts(startDate),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (onVisibilityChanged != null || actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppComponentTokens.cardPadding - AppSpacing.sm,
                0,
                AppComponentTokens.cardPadding - AppSpacing.sm,
                AppSpacing.xs,
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.xs,
                children: [
                  if (onVisibilityChanged != null) _visibilitySwitch(context),
                  ...actions,
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// The public switch with its label. MergeSemantics gives the Switch the label text, so a screen
  /// reader announces "Public league (visible to everyone)" with the on or off state as one control.
  Widget _visibilitySwitch(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MergeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Switch(
            value: league.isPublic,
            onChanged: visibilityBusy ? null : onVisibilityChanged,
          ),
          Flexible(
            child: Text(
              l10n.leagueVisibilityToggleLabel,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
