import 'package:flutter/material.dart';

import '../../components/empty_view.dart';
import '../../components/test_id.dart';
import '../../controllers/dashboard_controller.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league_summary.dart';
import 'dashboard_section_frame.dart';
import 'league_card.dart';

/// Grid widths: one column below [_twoColumnsFrom], two up to [_threeColumnsFrom], then three.
const double _twoColumnsFrom = 600;
const double _threeColumnsFrom = 900;

/// My leagues section of the dashboard (S19, S139): the user's leagues in Planned / Active / Finished
/// groups when `league.lifecycle` is on (empty groups left out), otherwise one flat list in the same
/// order. The create action (organizer only, S138) and the empty state's CTA are passed in.
class LeaguesSection extends StatelessWidget {
  const LeaguesSection({
    super.key,
    required this.controller,
    required this.lifecycle,
    required this.canCreate,
    required this.onCreate,
    required this.cardFor,
  });

  final DashboardController controller;
  final bool lifecycle;
  final bool canCreate;
  final VoidCallback onCreate;

  /// One card with its actions (built by the page, which owns the league actions).
  final LeagueCard Function(LeagueSummary league) cardFor;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DashboardSectionFrame(
      title: l10n.dashboardSectionLeagues,
      state: controller.state,
      error: controller.error,
      // A failed refresh keeps Retry on the refresh; a failed first load retries the load.
      onRetry: () =>
          controller.hasLoaded ? controller.refresh() : controller.load(),
      action: canCreate
          ? TestId(
              'create-league-button',
              child: FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add),
                label: Text(
                  l10n.dashboardCreateLeague,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
          : null,
      child: controller.total == 0
          ? EmptyView(
              icon: Icons.sports_volleyball,
              title: l10n.dashboardEmptyTitle,
              body: l10n.dashboardEmptyBody,
              // Without the organizer role the empty state has no create action at all.
              actionLabel: canCreate ? l10n.dashboardEmptyCta : null,
              onAction: canCreate ? onCreate : null,
            )
          : _groups(context, l10n),
    );
  }

  Widget _groups(BuildContext context, AppLocalizations l10n) {
    final groups = controller.groups;
    final sections = lifecycle
        ? [
            _Group(
              title: l10n.dashboardPlanned(groups.planned.length),
              leagues: groups.planned,
            ),
            _Group(
              title: l10n.dashboardActive(groups.started.length),
              leagues: groups.started,
            ),
            _Group(
              title: l10n.dashboardFinished(groups.finished.length),
              leagues: groups.finished,
            ),
          ]
        : [
            _Group(
              title: null,
              leagues: [
                ...groups.planned,
                ...groups.started,
                ...groups.finished,
              ],
            ),
          ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _columnsFor(constraints.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final section in sections)
              if (section.leagues.isNotEmpty) ...[
                if (section.title != null) ...[
                  Text(
                    section.title!,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                _CardGrid(
                  leagues: section.leagues,
                  columns: columns,
                  cardFor: cardFor,
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
          ],
        );
      },
    );
  }
}

int _columnsFor(double width) {
  if (width >= _threeColumnsFrom) return 3;
  if (width >= _twoColumnsFrom) return 2;
  return 1;
}

/// One titled group of leagues. A null [title] is the flat list (lifecycle flag off).
class _Group {
  const _Group({required this.title, required this.leagues});

  final String? title;
  final List<LeagueSummary> leagues;
}

/// Cards in rows of [columns]. Rows are plain Rows (no nested scrolling inside the page list).
class _CardGrid extends StatelessWidget {
  const _CardGrid({
    required this.leagues,
    required this.columns,
    required this.cardFor,
  });

  final List<LeagueSummary> leagues;
  final int columns;
  final LeagueCard Function(LeagueSummary league) cardFor;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var start = 0; start < leagues.length; start += columns) {
      final end = start + columns > leagues.length
          ? leagues.length
          : start + columns;
      final rowLeagues = leagues.sublist(start, end);
      if (rows.isNotEmpty) {
        rows.add(const SizedBox(height: AppComponentTokens.listGap));
      }
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < columns; i++) ...[
              if (i > 0) const SizedBox(width: AppComponentTokens.listGap),
              Expanded(
                child: i < rowLeagues.length
                    ? cardFor(rowLeagues[i])
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}
