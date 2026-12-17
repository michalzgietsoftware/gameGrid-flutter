import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_error_message.dart';
import '../../components/app_scaffold.dart';
import '../../components/confirm_dialog.dart';
import '../../components/pinned_tab_bar_delegate.dart';
import '../../components/error_view.dart';
import '../../components/test_id.dart';
import '../../components/loading_view.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/league_detail_controller.dart';
import '../../controllers/league_revision.dart';
import '../../controllers/league_start_date_controller.dart';
import '../../controllers/league_visibility_controller.dart';
import '../../controllers/invitations_controller.dart';
import '../../controllers/members_controller.dart';
import '../../controllers/schedule_controller.dart';
import '../../controllers/schedule_list_controller.dart';
import '../../controllers/standings_controller.dart';
import '../../controllers/teams_controller.dart';
import '../../domain/app_error.dart';
import '../../domain/feature_flags.dart';
import '../../domain/league_rules.dart';
import '../../domain/result.dart';
import '../../domain/start_readiness.dart';
import '../../models/league.dart';
import '../../models/league_member.dart';
import '../../models/team.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';
import 'delete_team_dialog.dart';
import 'league_header.dart';
import 'league_not_found_view.dart';
import 'league_share_section.dart';
import 'members_tab.dart';
import 'schedule_tab.dart';
import 'standings_tab.dart';
import 'start_date_dialog.dart';
import 'team_dialog.dart';
import 'team_link_actions.dart';
import 'teams_tab.dart';

/// Number of tabs without the Members tab: Teams, Schedule, Standings, in [LeagueTab] order.
const int _tabCount = 3;

/// Number of tabs with the Members tab (S123, owner and admin): the Members tab is the last one.
const int _tabCountWithMembers = 4;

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
    with TickerProviderStateMixin {
  bool _initialised = false;
  late LeagueDetailController _controller;
  late TeamsController _teams;
  late ScheduleController _schedule;
  late ScheduleListController _scheduleList;
  late StandingsController _standings;
  late LeagueRevision _revision;
  late LeagueVisibilityController _visibility;
  late LeagueStartDateController _startDate;
  MembersController? _members;
  // The pending invitations (S61), created with the Members tab for an owner only.
  InvitationsController? _invitations;
  // Created with the Members tab slot; [_tabsFor] replaces it when the league has no Members tab.
  late TabController _tabs;
  late int _shownTab;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: _tabCountWithMembers,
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
    _revision = _createRevision();
    _visibility = LeagueVisibilityController(Dependencies.of(context).leagues);
    _startDate = LeagueStartDateController(
      Dependencies.of(context).leagues,
      LeagueRules(Dependencies.of(context).flags),
    );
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
      _revision.dispose();
      _members?.dispose();
      _members = null;
      _invitations?.dispose();
      _invitations = null;
      _controller = _createController();
      _teams = _createTeams();
      _schedule = ScheduleController(Dependencies.of(context).schedule);
      _scheduleList = _createScheduleList();
      _standings = _createStandings();
      _revision = _createRevision();
      // The new controller loads on mount; the tab entry check starts from the current tab.
      _shownTab = widget.tab.index;
    }
    // URL changed (back or forward, or a link): move the tab bar to match. A tap already did. A tab
    // the league does not show (Members for a viewer) is left where it is.
    final target = widget.tab.index;
    if (target < _tabs.length && target != _tabs.index) _tabs.animateTo(target);
  }

  /// The tab controller for [count] tabs (S123). The count is 4 with the Members tab and 3 without, so
  /// the controller is replaced when the count differs. The selected tab is kept when it still exists,
  /// otherwise Teams is selected.
  TabController _tabsFor(int count) {
    if (_tabs.length == count) return _tabs;
    final index = _tabs.index < count ? _tabs.index : LeagueTab.teams.index;
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    _tabs = TabController(length: count, vsync: this, initialIndex: index)
      ..addListener(_onTabChanged);
    _shownTab = index;
    return _tabs;
  }

  /// The Members tab state (S123), created once per league. The role is the league's `myRole`, set by
  /// `getMine` for any member (S133); the owner is only the fallback when no role is set. Null without
  /// the membership service.
  MembersController? _membersFor(LeagueRole role) {
    final service = Dependencies.of(context).leagueMembers;
    if (service == null) return null;
    return _members ??= MembersController(
      service,
      widget.leagueId,
      callerRole: role,
    )..load();
  }

  /// The pending invitations (S61), created once per league for a caller who may manage members (owner).
  /// Null otherwise, or without the invitation service.
  InvitationsController? _invitationsFor(bool canManage) {
    final service = Dependencies.of(context).leagueInvitations;
    if (!canManage || service == null) return null;
    return _invitations ??= InvitationsController(service, widget.leagueId)
      ..load();
  }

  LeagueDetailController _createController() => LeagueDetailController(
    Dependencies.of(context).leagues,
    widget.leagueId,
    connectivity: Dependencies.of(context).connectivity,
  )..load();

  TeamsController _createTeams() => TeamsController(
    Dependencies.of(context).teams,
    widget.leagueId,
    links: Dependencies.of(context).teamLinks,
  )..load();

  /// Standings are computed from the teams and the FINISHED matches (S39).
  StandingsController _createStandings() {
    final deps = Dependencies.of(context);
    return StandingsController(deps.teams, deps.matches, widget.leagueId)
      ..load();
  }

  /// The changes of this league (S41). The listeners refresh the standings, the schedule list and
  /// the league header; none of them bumps it.
  LeagueRevision _createRevision() =>
      LeagueRevision()..addListener(_onLeagueChanged);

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

  /// Silent reload of the standings. Entering the tab calls it, and so does a league change (S41).
  void _refreshStandings() => _standings.refresh();

  /// A result was saved, a schedule generated or a team changed (S41). Each listener refreshes
  /// once: the standings and the schedule list silently, the league header (its status may have
  /// changed). The refreshes do not bump the revision, so this never loops.
  void _onLeagueChanged() {
    _refreshStandings();
    // A silent refresh keeps the error state, so a failed schedule load is retried in full.
    if (_scheduleList.state == ViewState.error) {
      unawaited(_scheduleList.load());
    } else {
      unawaited(_scheduleList.refresh());
    }
    unawaited(_controller.reload());
  }

  /// The team dialogs complete with true when a team was saved or deleted; the page bumps the
  /// revision. `mounted` is checked because the page may have gone while the dialog was open.
  Future<void> _addTeam() async {
    final saved = await showTeamDialog(
      context,
      teams: _teams,
      links: Dependencies.of(context).teamLinks,
    );
    if (saved && mounted) _revision.bump();
  }

  Future<void> _editTeam(Team team) async {
    final saved = await showTeamDialog(context, teams: _teams, team: team);
    if (saved && mounted) _revision.bump();
  }

  /// Cancels a pending link request (S98). The Teams tab refreshes its badges itself.
  Future<void> _revokeTeamLink(Team team) =>
      revokeTeamLink(context, teams: _teams, team: team);

  /// Removes the link of a team after a confirm (S98).
  Future<void> _unlinkTeam(Team team) async {
    await showUnlinkTeamDialog(context, teams: _teams, team: team);
  }

  Future<void> _deleteTeam(Team team) async {
    final deleted = await showDeleteTeamDialog(
      context,
      teams: _teams,
      team: team,
    );
    if (deleted && mounted) _revision.bump();
  }

  /// After a schedule was generated (S32): show the Schedule tab, then the league changed (the
  /// schedule, the table and the status).
  void _onScheduleCreated() {
    context.go(Routes.leagueTabPath(widget.leagueId, LeagueTab.schedule));
    // The old date range may not fit the new matches: the list falls back to the full range.
    _scheduleList.clearFilter();
    _revision.bump();
  }

  /// Switches the league public or private (S87, owner page). Going public asks first. On success the
  /// loaded league is replaced in place (no loading state); on failure the mapped error is shown and
  /// the switch keeps its value.
  Future<void> _setVisibility(League league, bool value) async {
    if (!value) {
      await _runVisibility(league, value);
      return;
    }
    final l10n = AppLocalizations.of(context);
    await showConfirmDialog(
      context,
      title: l10n.leagueVisibilityConfirmTitle,
      message: l10n.leagueVisibilityConfirmBody,
      confirmLabel: l10n.commonConfirm,
      onConfirm: () => _runVisibility(league, value),
    );
  }

  Future<Result<void>> _runVisibility(League league, bool value) async {
    final l10n = AppLocalizations.of(context);
    final result = await _visibility.setPublic(league.id, value);
    if (mounted) {
      switch (result) {
        case Ok(value: final updated):
          const SnackbarService().showSuccess(
            context,
            updated.isPublic
                ? l10n.leagueVisibilityMadePublic
                : l10n.leagueVisibilityMadePrivate,
          );
          _controller.replaceLeague(updated);
        case Err(:final error):
          const SnackbarService().showError(
            context,
            appErrorMessage(context, error),
          );
      }
    }
    return result.map((_) {});
  }

  /// Edits the start date of a PLANNED league (S132). On success the loaded league is replaced and the
  /// header (date, waiting notice) follows. The dialog completes with null when it was closed unsaved.
  Future<void> _editStartDate(League league) async {
    final updated = await showStartDateDialog(
      context,
      controller: _startDate,
      league: league,
    );
    if (updated != null && mounted) {
      const SnackbarService().showSuccess(
        context,
        AppLocalizations.of(context).startDateSaved,
      );
      _controller.replaceLeague(updated);
    }
  }

  @override
  void dispose() {
    _startDate.dispose();
    _visibility.dispose();
    _revision.dispose();
    _members?.dispose();
    _invitations?.dispose();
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
    return ListenableBuilder(
      listenable: Listenable.merge([
        _controller,
        _visibility,
        _teams,
        _scheduleList,
      ]),
      builder: (context, _) {
        final league = _controller.league;
        return AppScaffold(
          title: league?.name,
          // The parent route comes from the route table, the one source for back targets.
          backPath: Routes.backPathFor(Routes.leaguePath(widget.leagueId)),
          body: _body(context, league),
        );
      },
    );
  }

  /// Whether a PLANNED league waits for its start conditions (S132), from the teams and matches the
  /// page has already loaded. Null until both are loaded, so the notice never shows a guessed count.
  StartReadiness? _startReadiness(League league, FeatureFlags flags) {
    if (_teams.state != ViewState.ready ||
        _scheduleList.state != ViewState.ready) {
      return null;
    }
    return LeagueRules(flags).startReadiness(
      league,
      teamCount: _teams.teams.length,
      hasSchedule: _scheduleList.all.isNotEmpty,
      now: DateTime.now(),
    );
  }

  Widget _body(BuildContext context, League? league) {
    final error = _controller.error;
    if (_controller.state == ViewState.error && error != null) {
      if (error is NotFound) {
        return const TestId('league-not-found', child: LeagueNotFoundView());
      }
      return ErrorView(error: error, onRetry: _controller.load);
    }
    if (league == null) return const LoadingView();
    final l10n = AppLocalizations.of(context);
    final deps = Dependencies.of(context);
    final lifecycle = deps.flags.lifecycle;
    final rules = LeagueRules(deps.flags);
    // The Members tab (S123) is built for the owner and admins only (LeagueRules.canViewMembersAsRole).
    final role = league.myRole ?? LeagueRole.owner;
    final members = rules.canViewMembersAsRole(role) ? _membersFor(role) : null;
    final showMembers = members != null;
    final tabs = _tabsFor(showMembers ? _tabCountWithMembers : _tabCount);
    // The header scrolls away and the tab bar stays pinned (S51): at a large text scale on a
    // phone the header and the tab bar alone used to fill the screen, leaving the tabs no height.
    return NestedScrollView(
      headerSliverBuilder: (context, innerBoxIsScrolled) => [
        SliverToBoxAdapter(
          child: LeagueHeader(
            league: league,
            showLifecycle: lifecycle,
            onVisibilityChanged: (value) => _setVisibility(league, value),
            visibilityBusy: _visibility.busyIds.contains(league.id),
            shareSection: leagueShareSection(context, league),
            onEditStartDate: rules.canEditStartDateAsRole(league, role)
                ? () => _editStartDate(league)
                : null,
            startReadiness: _startReadiness(league, deps.flags),
          ),
        ),
        // The absorber takes the overlap of the pinned tab bar; each tab's scroll view injects it.
        SliverOverlapAbsorber(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
          sliver: SliverPersistentHeader(
            pinned: true,
            delegate: PinnedTabBarDelegate(
              TabBar(
                controller: tabs,
                tabs: [
                  Tab(text: l10n.leagueTabTeams),
                  Tab(text: l10n.leagueTabSchedule),
                  Tab(text: l10n.leagueTabStandings),
                  if (showMembers) Tab(text: l10n.membersTab),
                ],
              ),
            ),
          ),
        ),
      ],
      body: TabBarView(
        controller: tabs,
        children: [
          TeamsTab(
            controller: _teams,
            league: league,
            rules: LeagueRules(deps.flags),
            schedule: _schedule,
            onScheduleCreated: _onScheduleCreated,
            onAdd: _addTeam,
            onEdit: _editTeam,
            onDelete: _deleteTeam,
            canManageLink: rules.canManageTeamLinksAsRole(role),
            onRevoke: _revokeTeamLink,
            onUnlink: _unlinkTeam,
          ),
          ScheduleTab(
            controller: _scheduleList,
            canEnterResults: LeagueRules(deps.flags).canEnterResults(league),
            // S69: only the owner corrects a FINISHED result. The owner is derived from the league's
            // user_id against the signed-in user (getMine no longer filters by user_id, S133).
            canCorrectResults: LeagueRules(deps.flags).canCorrectResultAsRole(
              league,
              league.userId == deps.session.user?.id ? LeagueRole.owner : null,
            ),
            onResultSaved: _revision.bump,
          ),
          StandingsTab(controller: _standings),
          if (members != null)
            MembersTab(
              controller: members,
              rules: rules,
              invitations: _invitationsFor(rules.canManageMembersAsRole(role)),
            ),
        ],
      ),
    );
  }
}
