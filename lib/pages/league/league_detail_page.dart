import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/league_detail_controller.dart';
import '../../controllers/schedule_controller.dart';
import '../../controllers/schedule_list_controller.dart';
import '../../controllers/standings_controller.dart';
import '../../controllers/teams_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/league_rules.dart';
import '../../models/league.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';
import 'delete_team_dialog.dart';
import 'league_header.dart';
import 'schedule_tab.dart';
import 'standings_tab.dart';
import 'team_dialog.dart';
import 'teams_tab.dart';

/// Number of tabs: Teams, Schedule, Standings, in [LeagueTab] order.
const int _tabCount = 3;

/// Index of the Standings tab in [LeagueTab] order.
const int _standingsIndex = 2;

/// League page (S21, `/leagues/:leagueId`, SCR-LEAGUE shell).
///
/// The selected tab lives in the URL (`?tab=`): the route passes [tab], and a tap or swipe navigates
/// with `context.go`, which replaces the location, so the back button does not walk through tabs.
/// The controller is created from [Dependencies] and reloaded when the route's league id changes.
class LeagueDetailPage extends StatefulWidget {
  const LeagueDetailPage({
    super.key,
    required this.leagueId,
    required this.tab,
  });

  final String leagueId;
  final LeagueTab tab;

  @override
  State<LeagueDetailPage> createState() => _LeagueDetailPageState();
}

class _LeagueDetailPageState extends State<LeagueDetailPage>
    with SingleTickerProviderStateMixin {
  bool _initialised = false;
  late LeagueDetailController _controller;
  late TeamsController _teams;
  late ScheduleController _schedule;
  late ScheduleListController _scheduleList;
  late StandingsController _standings;
  late final TabController _tabs;
  late int _shownTab;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: _tabCount,
      vsync: this,
      initialIndex: widget.tab.index,
    )..addListener(_onTabChanged);
    _shownTab = widget.tab.index;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    _controller = _createController();
    _teams = _createTeams();
    _schedule = ScheduleController(Dependencies.of(context).schedule);
    _scheduleList = _createScheduleList();
    _standings = _createStandings();
  }

  @override
  void didUpdateWidget(LeagueDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leagueId != oldWidget.leagueId) {
      // Another league on the same route: never show the previous one under the new id.
      _controller.dispose();
      _teams.dispose();
      _schedule.dispose();
      _scheduleList.dispose();
      _standings.dispose();
      _controller = _createController();
      _teams = _createTeams();
      _schedule = ScheduleController(Dependencies.of(context).schedule);
      _scheduleList = _createScheduleList();
      _standings = _createStandings();
      // The new controller loads on mount; the tab entry check starts from the current tab.
      _shownTab = widget.tab.index;
    }
    // URL changed (back or forward, or a link): move the tab bar to match. A tap already did.
    if (widget.tab.index != _tabs.index) _tabs.animateTo(widget.tab.index);
  }

  LeagueDetailController _createController() =>
      LeagueDetailController(Dependencies.of(context).leagues, widget.leagueId)
        ..load();

  TeamsController _createTeams() =>
      TeamsController(Dependencies.of(context).teams, widget.leagueId)..load();

  /// Standings are computed from the teams and the FINISHED matches (S39).
  StandingsController _createStandings() {
    final deps = Dependencies.of(context);
    return StandingsController(deps.teams, deps.matches, widget.leagueId)
      ..load();
  }

  ScheduleListController _createScheduleList() =>
      ScheduleListController(Dependencies.of(context).matches, widget.leagueId)
        ..load();

  /// A finished tap or swipe on a tab writes the tab to the URL. A changed URL is handled in
  /// [didUpdateWidget], so the two never loop: the index already matches the route then.
  void _onTabChanged() {
    if (_tabs.indexIsChanging) return;
    // Entering the Standings tab reloads it silently (the rows stay on screen meanwhile).
    if (_tabs.index == _standingsIndex && _shownTab != _standingsIndex) {
      _refreshStandings();
    }
    _shownTab = _tabs.index;
    final tab = LeagueTab.values[_tabs.index];
    if (tab == widget.tab) return;
    context.go(Routes.leagueTabPath(widget.leagueId, tab));
  }

  /// Silent reload of the standings. Entering the tab calls it; S41 calls it after a result is saved.
  void _refreshStandings() => _standings.refresh();

  /// After a schedule was generated (S32): show the Schedule tab, reload its matches and refresh the
  /// league, whose status may have changed.
  void _onScheduleCreated() {
    context.go(Routes.leagueTabPath(widget.leagueId, LeagueTab.schedule));
    _scheduleList.load();
    _controller.reload();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _teams.dispose();
    _schedule.dispose();
    _scheduleList.dispose();
    _standings.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final league = _controller.league;
        return AppScaffold(
          title: league?.name ?? l10n.leagueTitle,
          // The parent route comes from the route table, the one source for back targets.
          backPath: Routes.backPathFor(Routes.leaguePath(widget.leagueId)),
          body: _body(context, league),
        );
      },
    );
  }

  Widget _body(BuildContext context, League? league) {
    final error = _controller.error;
    if (_controller.state == ViewState.error && error != null) {
      if (error is NotFound) return const _LeagueNotFoundView();
      return ErrorView(error: error, onRetry: _controller.load);
    }
    if (league == null) return const LoadingView();
    final l10n = AppLocalizations.of(context);
    final deps = Dependencies.of(context);
    final lifecycle = deps.flags.lifecycle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LeagueHeader(league: league, showLifecycle: lifecycle),
        TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: l10n.leagueTabTeams),
            Tab(text: l10n.leagueTabSchedule),
            Tab(text: l10n.leagueTabStandings),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              TeamsTab(
                controller: _teams,
                league: league,
                rules: LeagueRules(deps.flags),
                schedule: _schedule,
                onScheduleCreated: _onScheduleCreated,
                onAdd: () => showTeamDialog(context, teams: _teams),
                onEdit: (team) =>
                    showTeamDialog(context, teams: _teams, team: team),
                onDelete: (team) =>
                    showDeleteTeamDialog(context, teams: _teams, team: team),
              ),
              ScheduleTab(
                controller: _scheduleList,
                canEnterResults: LeagueRules(deps.flags)
                    .canEnterResults(league),
              ),
              StandingsTab(controller: _standings),
            ],
          ),
        ),
      ],
    );
  }
}

/// Not-found state. Same text for an unknown id and for another user's league (no existence hint).
class _LeagueNotFoundView extends StatelessWidget {
  const _LeagueNotFoundView();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: AppLayout.feedbackIconSize,
              color: scheme.error,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              l10n.leagueNotFound,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: () => context.go(Routes.dashboard),
              child: Text(l10n.leagueBackToDashboard),
            ),
          ],
        ),
      ),
    );
  }
}
