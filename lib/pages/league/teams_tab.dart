import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/test_id.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/schedule_controller.dart';
import '../../controllers/teams_controller.dart';
import '../../domain/app_error.dart';
import '../../domain/league_rules.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league.dart';
import '../../models/team.dart';
import '../../design/tokens.dart';
import 'schedule_generate_section.dart';
import 'tab_scroll_view.dart';
import 'team_card.dart';

/// Teams tab of the league page (S26): the add button, then the schedule section (S32), the team
/// cards, the empty state or the loading and error states of [controller].
///
/// The page passes the league (for its status) and the [LeagueRules] built from the feature flags.
/// Add, Edit and Delete are constructor callbacks: the page wires Add and Edit to the team dialog (S27)
/// and Delete to the confirm dialog (S28). When the team
/// cannot change (`LeagueRules.canModifyTeams` is false) the buttons are disabled, the blocker's
/// conflict text is shown under the Add button and as the tooltip of each disabled button. A failed
/// background refresh shows its message under the Add button and keeps the list on screen.
///
/// [schedule] and [onScheduleCreated] drive the Generate schedule button (S32): the page creates the
/// [ScheduleController] and switches to the Schedule tab and reloads the league in the callback.
class TeamsTab extends StatelessWidget {
  const TeamsTab({
    super.key,
    required this.controller,
    required this.league,
    required this.rules,
    required this.schedule,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onScheduleCreated,
    this.canManageLink = false,
    this.onRevoke,
    this.onUnlink,
    this.onRenew,
    this.readinessNoticeShown = false,
  });

  final TeamsController controller;
  final League league;
  final LeagueRules rules;
  final ScheduleController schedule;
  final VoidCallback onAdd;
  final ValueChanged<Team> onEdit;
  final ValueChanged<Team> onDelete;
  final VoidCallback onScheduleCreated;

  /// Owner and admin may cancel pending link requests and unlink teams (S98); a viewer sees badges only.
  final bool canManageLink;
  final ValueChanged<Team>? onRevoke;
  final ValueChanged<Team>? onUnlink;

  /// Renews a declined invitation (S140), owner and admin only.
  final ValueChanged<Team>? onRenew;

  /// The header shows the start readiness notice (S166); the min-teams box is left out then.
  final bool readinessNoticeShown;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final editable = rules.canModifyTeams(league);
    final blocker = rules.teamChangeBlocker(league);
    final frozenMessage = blocker == null
        ? null
        : appErrorMessage(context, Conflict(blocker));
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => TabScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ScheduleGenerateSection(
                  leading: editable
                      ? TestId(
                          'add-team-button',
                          child: FilledButton.icon(
                            onPressed: onAdd,
                            icon: const Icon(Icons.add),
                            label: Text(l10n.teamsAdd),
                          ),
                        )
                      : Tooltip(
                          message: frozenMessage ?? '',
                          child: FilledButton.icon(
                            onPressed: null,
                            icon: const Icon(Icons.add),
                            label: Text(l10n.teamsAdd),
                          ),
                        ),
                  // Keyed by league: another league on the same route gets fresh messages and no
                  // result of the previous league.
                  key: ValueKey(league.id),
                  league: league,
                  teamCount: controller.activeTeamCount,
                  teamsReady: controller.state == ViewState.ready,
                  rules: rules,
                  schedule: schedule,
                  onCreated: onScheduleCreated,
                  readinessNoticeShown: readinessNoticeShown,
                ),
                const SizedBox(height: AppSpacing.xs),
                if (frozenMessage != null) ...[
                  // Visible reason for keyboard and screen reader users; the tooltip repeats it.
                  Text(
                    frozenMessage,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
                if (controller.refreshError case final refreshError?) ...[
                  Text(
                    appErrorMessage(context, refreshError),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
              ],
            ),
          ),
          ..._body(context, l10n, editable, frozenMessage),
        ],
      ),
    );
  }

  /// The team list as slivers, or the loading, error and empty states filling the rest.
  List<Widget> _body(
    BuildContext context,
    AppLocalizations l10n,
    bool editable,
    String? frozenMessage,
  ) {
    final error = controller.error;
    if (controller.state == ViewState.error && error != null) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: ErrorView(error: error, onRetry: controller.load),
        ),
      ];
    }
    if (controller.state == ViewState.idle ||
        controller.state == ViewState.loading) {
      return const [
        SliverFillRemaining(hasScrollBody: false, child: LoadingView()),
      ];
    }
    final teams = controller.teams;
    if (teams.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Text(
              l10n.teamsEmpty,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
      ];
    }
    return [
      SliverList.builder(
        itemCount: teams.length,
        itemBuilder: (context, index) {
          final team = teams[index];
          return Padding(
            padding: EdgeInsets.only(
              bottom: index == teams.length - 1 ? 0 : AppSpacing.sm,
            ),
            child: TeamCard(
              team: team,
              editable: editable,
              frozenMessage: frozenMessage,
              onEdit: editable ? () => onEdit(team) : null,
              onDelete: editable ? () => onDelete(team) : null,
              link: teamLinkStateOf(team, controller.pendingByTeam),
              canManageLink: canManageLink,
              onRevoke: onRevoke == null ? null : () => onRevoke!(team),
              onUnlink: onUnlink == null ? null : () => onUnlink!(team),
              onRenew: onRenew == null ? null : () => onRenew!(team),
            ),
          );
        },
      ),
    ];
  }
}
