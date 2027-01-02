import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../controllers/dashboard_sections_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';
import 'dashboard_section_frame.dart';

/// My teams summary on the dashboard (S139): the first teams of the user and a link to the full My
/// teams page. Create team (team owner only) is a gold button at the end of the heading row and opens My teams, where the create
/// dialog lives.
class TeamsSection extends StatelessWidget {
  const TeamsSection({
    super.key,
    required this.controller,
    required this.canCreate,
  });

  final DashboardSectionsController controller;

  /// True with the team owner role (S138): the section gets Create team.
  final bool canCreate;

  @override
  Widget build(BuildContext context) {
    // Rebuilds on its own when the section's data or state changes.
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _content(context),
    );
  }

  Widget _content(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final teams = controller.teamsPreview;
    return DashboardSectionFrame(
      title: l10n.dashboardSectionTeams,
      state: controller.stateOf(DashboardSection.teams),
      error: controller.errorOf(DashboardSection.teams),
      onRetry: () => controller.retry(DashboardSection.teams),
      action: canCreate
          ? FilledButton.icon(
              onPressed: () => context.go(Routes.myTeams),
              icon: const Icon(Icons.add),
              label: Text(
                l10n.teamCreate,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (teams.isEmpty)
            Text(l10n.myTeamsEmpty)
          else ...[
            for (final team in teams)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(team.name),
                subtitle: team.city == null ? null : Text(team.city!),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go(Routes.teamManagePath(team.id)),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => context.go(Routes.myTeams),
                child: Text(l10n.dashboardAllTeams),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }
}
