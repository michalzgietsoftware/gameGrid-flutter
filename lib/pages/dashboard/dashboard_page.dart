import 'package:flutter/material.dart';

import '../../app_dependencies.dart';
import '../../components/app_error_message.dart';
import '../../components/app_scaffold.dart';
import '../../components/confirm_dialog.dart';
import '../../components/empty_view.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/page_heading.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/account_roles_controller.dart';
import '../../controllers/dashboard_controller.dart';
import '../../controllers/dashboard_sections_controller.dart';
import '../../controllers/league_actions_controller.dart';
import '../../controllers/league_visibility_controller.dart';
import '../../controllers/notifications_controller.dart';
import '../../design/tokens.dart';
import '../../domain/league_rules.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/account_role.dart';
import '../../models/league_summary.dart';
import 'create_league_dialog.dart';
import 'league_card.dart';
import 'leagues_section.dart';
import 'notifications_section.dart';
import 'refereeing_section.dart';
import 'statistics_section.dart';
import 'teams_section.dart';

/// Dashboard (`/dashboard`, S19, S139, S141): a page of sections, each shown when the user's account role or
/// data unlocks it, in the fixed order Notifications (only while an answer waits, S141), My teams, My
/// leagues, My refereeing, Statistics. A section with neither a role nor content is left out; with no
/// section at all the no-roles state shows.
///
/// The page builds the controllers from [Dependencies] and loads them on each visit (a new page instance).
/// The section widgets render their own state; this page owns the league actions (delete, archive,
/// visibility, create) and their snackbars.
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  bool _initialised = false;
  late DashboardController _controller;
  late DashboardSectionsController _sections;
  late LeagueActionsController _actions;
  late LeagueVisibilityController _visibility;
  late LeagueRules _rules;
  late AccountRolesController _roles;

  /// Null without the team link or referee service (partial test dependencies): the section is not built.
  NotificationsController? _notifications;
  bool _notificationsRequested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final deps = Dependencies.of(context);
    _roles = deps.accountRoles;
    _rules = LeagueRules(deps.flags);
    _controller = DashboardController(
      deps.leagues,
      connectivity: deps.connectivity,
    )..load();
    // bootstrapApp and the test helper always wire these services.
    _sections = DashboardSectionsController(
      deps.accountRoles,
      deps.teamProfiles!,
      deps.leagues,
      deps.matchReferees!,
      deps.teamRoster!,
    )..load();
    _actions = LeagueActionsController(
      deps.leagues,
      _rules,
      onVersionMismatch: () => _controller.refresh(),
    );
    _visibility = LeagueVisibilityController(deps.leagues);
    final links = deps.teamLinks;
    final referees = deps.matchReferees;
    if (links != null && referees != null) {
      _notifications = NotificationsController(links, referees, _roles);
      _roles.addListener(_loadNotificationsWhenRolesKnown);
      _loadNotificationsWhenRolesKnown();
    }
  }

  /// The notifications read the referee role, so they load once the roles are known (once per visit).
  void _loadNotificationsWhenRolesKnown() {
    final notifications = _notifications;
    if (notifications == null || _notificationsRequested || !_roles.loaded) {
      return;
    }
    _notificationsRequested = true;
    notifications.load();
  }

  /// An answer in the Notifications section refreshes the section the item belongs to (S141).
  void _afterNotificationAnswered(PendingItem item) {
    final section = switch (item) {
      TeamLinkItem() => DashboardSection.teams,
      RefereeAssignmentItem() => DashboardSection.refereeing,
    };
    _sections.refreshSection(section);
  }

  @override
  void dispose() {
    _roles.removeListener(_loadNotificationsWhenRolesKnown);
    _notifications?.dispose();
    _controller.dispose();
    _sections.dispose();
    _actions.dispose();
    _visibility.dispose();
    super.dispose();
  }

  /// Confirms and deletes a PLANNED league (S23). On success: success snackbar and list refresh. On
  /// failure the dialog stays open with the inline error and an error snackbar is shown as well.
  Future<void> _deleteLeague(LeagueSummary league) async {
    final l10n = AppLocalizations.of(context);
    final done = await showConfirmDialog(
      context,
      title: l10n.deleteLeagueTitle,
      message:
          '${l10n.deleteLeagueQuestion(league.name)}\n\n${l10n.deleteLeagueWarning}',
      confirmLabel: l10n.commonDelete,
      destructive: true,
      onConfirm: () => _runAction(
        () => _actions.delete(league.id, league.status),
        failureTitle: l10n.deleteLeagueFailed,
      ),
    );
    if (!done || !mounted) return;
    const SnackbarService().showSuccess(
      context,
      l10n.deleteLeagueDone(league.name),
    );
    _controller.refresh();
  }

  /// Confirms and archives a STARTED or FINISHED league (S23). Same flow as delete; a failure shows
  /// the mapped error without a title.
  Future<void> _archiveLeague(LeagueSummary league) async {
    final l10n = AppLocalizations.of(context);
    final done = await showConfirmDialog(
      context,
      title: l10n.archiveLeagueTitle,
      message: l10n.archiveLeagueBody,
      confirmLabel: l10n.commonArchive,
      onConfirm: () => _runAction(
        () => _actions.archive(league.id, league.status, league.version),
      ),
    );
    if (!done || !mounted) return;
    const SnackbarService().showSuccess(
      context,
      l10n.archiveLeagueDone(league.name),
    );
    _controller.refresh();
  }

  /// Runs one action for the confirm dialog and shows an error snackbar on failure. [failureTitle]
  /// (when given) is the first line of that snackbar.
  Future<Result<void>> _runAction(
    Future<Result<void>> Function() action, {
    String? failureTitle,
  }) async {
    final result = await action();
    if (result case Err(:final error) when mounted) {
      final message = appErrorMessage(context, error);
      const SnackbarService().showError(
        context,
        failureTitle == null ? message : '$failureTitle\n$message',
      );
    }
    return result;
  }

  /// The S23 action buttons of one card, from [LeagueRules] (flags and state). Disabled while the
  /// league has a request in flight.
  List<Widget> _actionsFor(BuildContext context, LeagueSummary league) {
    final l10n = AppLocalizations.of(context);
    final busy = _actions.busyIds.contains(league.id);
    return [
      if (_rules.canDeleteStatus(league.status))
        IconButton(
          tooltip: l10n.deleteLeagueTitle,
          icon: const Icon(Icons.delete_outline),
          onPressed: busy ? null : () => _deleteLeague(league),
        ),
      if (_rules.canArchiveStatus(league.status))
        IconButton(
          tooltip: l10n.archiveLeagueTitle,
          icon: const Icon(Icons.archive_outlined),
          onPressed: busy ? null : () => _archiveLeague(league),
        ),
    ];
  }

  /// Switches a league public or private (S87). Going public asks first; going private does not. On
  /// success the list refreshes; on failure the mapped error is shown and the switch keeps its value.
  Future<void> _setVisibility(LeagueSummary league, bool value) async {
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

  /// One visibility change: success snackbar and refresh, or the error snackbar. Shared by the
  /// confirm dialog (which stays open on an Err) and the direct switch.
  Future<Result<void>> _runVisibility(LeagueSummary league, bool value) async {
    final l10n = AppLocalizations.of(context);
    final result = await _visibility.setPublic(league.id, value);
    if (mounted) {
      switch (result) {
        case Ok():
          const SnackbarService().showSuccess(
            context,
            value
                ? l10n.leagueVisibilityMadePublic
                : l10n.leagueVisibilityMadePrivate,
          );
          _controller.refresh();
        case Err(:final error):
          const SnackbarService().showError(
            context,
            appErrorMessage(context, error),
          );
      }
    }
    return result.map((_) {});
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

  /// Pull to refresh: the league list, the section data and the notifications, in the background.
  Future<void> _refreshAll() async {
    await Future.wait([
      _controller.refresh(),
      _sections.refresh(),
      if (_notifications != null) _notifications!.refresh(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      title: l10n.dashboardTitle,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeading(l10n.dashboardTitle),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                _roles,
                _sections,
                _controller,
                _actions,
                _visibility,
                ?_notifications,
              ]),
              builder: (context, _) => _body(context),
            ),
          ),
        ],
      ),
    );
  }

  /// The sections, or a placeholder while the roles (or the first section reads) are pending.
  Widget _body(BuildContext context) {
    // The sections wait for the roles: a role decides whether a section shows at all. A first read that
    // failed shows its error with Retry, not a placeholder that never ends.
    if (!_roles.loaded) {
      final roleError = _roles.error;
      if (roleError != null) {
        return ErrorView(error: roleError, onRetry: _roles.refresh);
      }
      return const LoadingView(skeleton: true);
    }
    // Notifications come first, and only while something waits (or its read failed).
    final notifications = _notifications;
    final visible = [
      if (notifications != null && notifications.showSection)
        DashboardSection.notifications,
      ..._sections.visible,
    ];
    if (visible.isEmpty) {
      if (_sections.noRoles && (notifications?.settled ?? true)) {
        return _noRoles(context);
      }
      return const LoadingView(skeleton: true);
    }
    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        children: [
          for (final section in visible) ...[
            _sectionView(context, section),
            const SizedBox(height: AppSpacing.lg),
          ],
        ],
      ),
    );
  }

  /// One section widget. A new section is one more case here, at the position its enum value has.
  Widget _sectionView(BuildContext context, DashboardSection section) {
    final lifecycle = Dependencies.of(context).flags.lifecycle;
    return switch (section) {
      // Listed only while the controller exists and shows (see _body).
      DashboardSection.notifications => NotificationsSection(
        controller: _notifications!,
        onAnswered: _afterNotificationAnswered,
      ),
      DashboardSection.teams => TeamsSection(
        controller: _sections,
        canCreate: _roles.has(AccountRole.teamOwner),
      ),
      DashboardSection.leagues => LeaguesSection(
        controller: _controller,
        lifecycle: lifecycle,
        // Creating a league needs the organizer role (S138); the database refuses it otherwise.
        canCreate: _roles.has(AccountRole.organizer),
        onCreate: _createLeague,
        cardFor: (league) => _card(context, league, lifecycle),
      ),
      DashboardSection.refereeing => RefereeingSection(controller: _sections),
      DashboardSection.statistics => StatisticsSection(controller: _sections),
    };
  }

  /// The no-roles state: nothing to show until the account gets a role or data.
  Widget _noRoles(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: constraints.maxHeight,
              child: EmptyView(
                icon: Icons.person_outline,
                title: l10n.dashboardNoRolesTitle,
                body: l10n.dashboardNoRolesBody,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One card with its S23 actions and its S87 visibility switch (owner only, the dashboard is the
  /// owner's list). The text part opens the league page.
  LeagueCard _card(BuildContext context, LeagueSummary league, bool lifecycle) {
    return LeagueCard(
      league: league,
      showLifecycle: lifecycle,
      actions: _actionsFor(context, league),
      onVisibilityChanged: (value) => _setVisibility(league, value),
      visibilityBusy: _visibility.busyIds.contains(league.id),
    );
  }
}
