import 'package:flutter/material.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/empty_view.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/dashboard_controller.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league_summary.dart';
import 'create_league_dialog.dart';
import 'league_card.dart';

/// Grid widths: one column below [_twoColumnsFrom], two up to [_threeColumnsFrom], then three.
const double _twoColumnsFrom = 600;
const double _threeColumnsFrom = 900;

/// Dashboard (S19, `/dashboard`, SCR-DASHBOARD list part).
///
/// Shows the user's leagues in Planned / Active / Finished sections when `league.lifecycle` is on
/// (empty sections are left out), otherwise one flat list in the same order. The controller is
/// created here from [Dependencies]; a new visit builds a new page, so the list loads again on return.
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  bool _initialised = false;
  late DashboardController _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _controller = DashboardController(Dependencies.of(context).leagues)..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Opens the create league form (S20). A created league reloads the list in the background and
  /// shows a success snackbar.
  Future<void> _createLeague() async {
    final league = await showCreateLeague(context);
    if (league == null || !mounted) return;
    _controller.refresh();
    const SnackbarService().showSuccess(
      context,
      AppLocalizations.of(context).createLeagueSuccess,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      title: l10n.dashboardTitle,
      actions: [
        TextButton(
          onPressed: _createLeague,
          child: Text(l10n.dashboardCreateLeague),
        ),
      ],
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final controller = _controller;
    final l10n = AppLocalizations.of(context);
    if (!controller.hasLoaded) {
      if (controller.state == ViewState.error) {
        return _refreshable(
          ErrorView(error: controller.error!, onRetry: controller.load),
        );
      }
      return const LoadingView(skeleton: true);
    }
    if (controller.state == ViewState.error) {
      // A failed refresh: the error replaces the list, Retry tries again.
      return _refreshable(
        ErrorView(error: controller.error!, onRetry: controller.refresh),
      );
    }
    if (controller.total == 0) {
      return _refreshable(
        EmptyView(
          icon: Icons.sports_volleyball,
          title: l10n.dashboardEmptyTitle,
          body: l10n.dashboardEmptyBody,
          actionLabel: l10n.dashboardEmptyCta,
          onAction: _createLeague,
        ),
      );
    }
    final lifecycle = Dependencies.of(context).flags.lifecycle;
    final groups = controller.groups;
    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = _columnsFor(constraints.maxWidth);
          final sections = lifecycle
              ? [
                  _Section(
                    title: l10n.dashboardPlanned(groups.planned.length),
                    leagues: groups.planned,
                  ),
                  _Section(
                    title: l10n.dashboardActive(groups.started.length),
                    leagues: groups.started,
                  ),
                  _Section(
                    title: l10n.dashboardFinished(groups.finished.length),
                    leagues: groups.finished,
                  ),
                ]
              : [
                  _Section(
                    title: null,
                    leagues: [
                      ...groups.planned,
                      ...groups.started,
                      ...groups.finished,
                    ],
                  ),
                ];
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            children: [
              for (final section in sections)
                if (section.leagues.isNotEmpty) ...[
                  if (section.title != null) ...[
                    Text(
                      section.title!,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  _CardGrid(
                    leagues: section.leagues,
                    columns: columns,
                    showLifecycle: lifecycle,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
            ],
          );
        },
      ),
    );
  }

  /// Wraps a state view so pull-to-refresh works while it is shown.
  Widget _refreshable(Widget child) {
    return RefreshIndicator(
      onRefresh: _controller.refresh,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [SizedBox(height: constraints.maxHeight, child: child)],
        ),
      ),
    );
  }
}

int _columnsFor(double width) {
  if (width >= _threeColumnsFrom) return 3;
  if (width >= _twoColumnsFrom) return 2;
  return 1;
}

/// One titled group of leagues. A null [title] is the flat list (lifecycle flag off).
class _Section {
  const _Section({required this.title, required this.leagues});

  final String? title;
  final List<LeagueSummary> leagues;
}

/// Cards in rows of [columns]. Rows are plain Rows (no nested scrolling inside the page list).
class _CardGrid extends StatelessWidget {
  const _CardGrid({
    required this.leagues,
    required this.columns,
    required this.showLifecycle,
  });

  final List<LeagueSummary> leagues;
  final int columns;
  final bool showLifecycle;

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
                    ? LeagueCard(
                        league: rowLeagues[i],
                        showLifecycle: showLifecycle,
                      )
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
