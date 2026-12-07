import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/teams_controller.dart';
import '../../domain/app_error.dart';
import '../../domain/league_rules.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league.dart';
import '../../models/team.dart';
import '../../design/tokens.dart';
import 'team_card.dart';

/// Teams tab of the league page (S26): the add button, then the team cards, the empty state or the
/// loading and error states of [controller].
///
/// The page passes the league (for its status) and the [LeagueRules] built from the feature flags.
/// Add and Edit are constructor callbacks wired to the team dialog (S27). Delete is still a callback
/// the page passes as a no-op until S28 wires it, so that button shows but does nothing. When the team
/// cannot change (`LeagueRules.canModifyTeams` is false) the buttons are disabled, the blocker's
/// conflict text is shown under the Add button and as the tooltip of each disabled button. A failed
/// background refresh shows its message under the Add button and keeps the list on screen.
class TeamsTab extends StatelessWidget {
  const TeamsTab({
    super.key,
    required this.controller,
    required this.league,
    required this.rules,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  final TeamsController controller;
  final League league;
  final LeagueRules rules;
  final VoidCallback onAdd;
  final ValueChanged<Team> onEdit;
  final ValueChanged<Team> onDelete;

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
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: editable
                ? FilledButton.icon(
                    onPressed: onAdd,
                    icon: const Icon(Icons.add),
                    label: Text(l10n.teamsAdd),
                  )
                : Tooltip(
                    message: frozenMessage ?? '',
                    child: FilledButton.icon(
                      onPressed: null,
                      icon: const Icon(Icons.add),
                      label: Text(l10n.teamsAdd),
                    ),
                  ),
          ),
          if (frozenMessage != null) ...[
            const SizedBox(height: AppSpacing.xs),
            // Visible reason for keyboard and screen reader users; the tooltip repeats it.
            Text(frozenMessage, style: Theme.of(context).textTheme.bodyMedium),
          ],
          if (controller.refreshError case final refreshError?) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              appErrorMessage(context, refreshError),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Expanded(child: _body(context, l10n, editable, frozenMessage)),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    AppLocalizations l10n,
    bool editable,
    String? frozenMessage,
  ) {
    final error = controller.error;
    if (controller.state == ViewState.error && error != null) {
      return ErrorView(error: error, onRetry: controller.load);
    }
    if (controller.state == ViewState.idle ||
        controller.state == ViewState.loading) {
      return const LoadingView();
    }
    final teams = controller.teams;
    if (teams.isEmpty) {
      return Center(
        child: Text(
          l10n.teamsEmpty,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      );
    }
    return ListView.separated(
      itemCount: teams.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final team = teams[index];
        return TeamCard(
          team: team,
          editable: editable,
          frozenMessage: frozenMessage,
          onEdit: editable ? () => onEdit(team) : null,
          onDelete: editable ? () => onDelete(team) : null,
        );
      },
    );
  }
}
