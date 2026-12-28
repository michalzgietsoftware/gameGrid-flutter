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
import '../../components/test_id.dart';
import '../../controllers/account_roles_controller.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/dashboard_controller.dart';
import '../../controllers/league_actions_controller.dart';
import '../../controllers/league_visibility_controller.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../domain/league_rules.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/account_role.dart';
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
  late LeagueActionsController _actions;
  late LeagueVisibilityController _visibility;
  late LeagueRules _rules;
  late AccountRolesController _roles;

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
    _actions = LeagueActionsController(
      deps.leagues,
      _rules,
      onVersionMismatch: () => _controller.refresh(),
    );
    _visibility = LeagueVisibilityController(deps.leagues);
  }

  @override
  void dispose() {
    _controller.dispose();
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Creating a league needs the organizer role (S138); the database refuses it otherwise.
    return ListenableBuilder(
      listenable: _roles,
      builder: (context, _) {
        final canCreate = _roles.has(AccountRole.organizer);
        return AppScaffold(
          title: l10n.dashboardTitle,
          actions: [
            if (canCreate)
              TestId(
                'create-league-button',
                child: TextButton(
                  onPressed: _createLeague,
                  child: Text(
                    l10n.dashboardCreateLeague,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
          ],
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageHeading(l10n.dashboardTitle),
              Expanded(
                child: ListenableBuilder(
                  listenable: Listenable.merge([
                    _controller,
                    _actions,
                    _visibility,
                  ]),
                  builder: (context, _) => _body(context),
                ),
              ),
            ],
          ),
        );
      },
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
      final canCreate = _roles.has(AccountRole.organizer);
      return _refreshable(
        EmptyView(
          icon: Icons.sports_volleyball,
          title: l10n.dashboardEmptyTitle,
          body: l10n.dashboardEmptyBody,
          // Without the organizer role the empty state has no create action at all.
          actionLabel: canCreate ? l10n.dashboardEmptyCta : null,
          onAction: canCreate ? _createLeague : null,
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
                    cardFor: (league) => _card(context, league, lifecycle),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
            ],
          );
        },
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
