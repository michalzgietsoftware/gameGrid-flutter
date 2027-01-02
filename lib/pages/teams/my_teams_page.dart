import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/confirm_dialog.dart';
import '../../components/empty_view.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/page_heading.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/account_roles_controller.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/my_teams_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/account_role.dart';
import '../../models/team_profile.dart';
import '../../router/routes.dart';
import 'link_requests_section.dart';
import 'team_create_dialog.dart';
import 'team_messages.dart';

/// My teams (S97, `/teams`): the teams the signed-in user manages, the limit counter and the create
/// action. A row opens the team editor; the delete button asks first (owner only on the server).
///
/// The controller is created in State from [Dependencies] and loaded on each visit. The create
/// button needs the team owner account role (S138): without it a short note replaces the button. The
/// button is disabled at the limit; the server's own refusal is shown as text too.
class MyTeamsPage extends StatefulWidget {
  const MyTeamsPage({super.key});

  @override
  State<MyTeamsPage> createState() => _MyTeamsPageState();
}

class _MyTeamsPageState extends State<MyTeamsPage> {
  bool _initialised = false;
  late MyTeamsController _controller;
  late AccountRolesController _roles;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final deps = Dependencies.of(context);
    // bootstrapApp and the test helper always wire both services.
    _roles = deps.accountRoles;
    _controller = MyTeamsController(
      deps.teamProfiles!,
      deps.remoteConfig!,
      accountRoles: _roles,
    )..load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final l10n = AppLocalizations.of(context);
    final team = await showTeamCreateDialog(context, _controller);
    if (team == null || !mounted) return;
    const SnackbarService().showSuccess(context, l10n.teamCreated);
  }

  /// Confirms, then deletes. The dialog only asks; the result of the call is shown here, so a
  /// refusal (a manager who is not the owner) gets its own text.
  Future<void> _delete(TeamProfile team) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: team.name,
      message: l10n.teamDeleteConfirm,
      confirmLabel: l10n.commonDelete,
      destructive: true,
      onConfirm: () async => const Ok<void>(null),
    );
    if (!confirmed || !mounted) return;
    final result = await _controller.delete(team.id);
    if (!mounted) return;
    final snackbar = const SnackbarService();
    switch (result) {
      case Ok<void>():
        snackbar.showSuccess(context, l10n.teamProfileDeleted);
      case Err<void>(:final error) when error is NotFound:
        snackbar.showError(context, l10n.myTeamsNotOwner);
      case Err<void>(:final error):
        snackbar.showError(context, teamErrorMessage(context, error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      title: l10n.myTeamsTitle,
      backPath: Routes.dashboard,
      body: ListenableBuilder(
        listenable: Listenable.merge([_controller, _roles]),
        builder: (context, _) {
          switch (_controller.state) {
            case ViewState.idle:
            case ViewState.loading:
              return const LoadingView();
            case ViewState.error:
              return ErrorView(
                error: _controller.error!,
                onRetry: _controller.load,
              );
            case ViewState.ready:
              return _Content(
                controller: _controller,
                roles: _roles,
                onCreate: _create,
                onOpen: (team) => context.go(Routes.teamManagePath(team.id)),
                onDelete: _delete,
              );
          }
        },
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.controller,
    required this.roles,
    required this.onCreate,
    required this.onOpen,
    required this.onDelete,
  });

  final MyTeamsController controller;
  final AccountRolesController roles;
  final VoidCallback onCreate;
  final ValueChanged<TeamProfile> onOpen;
  final ValueChanged<TeamProfile> onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final teams = controller.teams;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        // The button keeps its own width; when heading and button do not fit
        // on one line (narrow phones), the button moves to a second line.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          children: [
            PageHeading(l10n.myTeamsTitle),
            // Hidden while the roles are not read yet, so no button flashes and then disappears.
            if (roles.has(AccountRole.teamOwner))
              FilledButton.icon(
                onPressed: controller.canCreate ? onCreate : null,
                icon: const Icon(Icons.add),
                label: Text(
                  l10n.teamCreate,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.myTeamsCounter(teams.length, controller.limit),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (roles.has(AccountRole.teamOwner)) ...[
          if (!controller.canCreate)
            Text(
              l10n.myTeamsLimitReached,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ] else if (roles.loaded)
          Text(
            l10n.myTeamsNoTeamOwnerRole,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        // The inbox (S98) is hidden when it has nothing to show; it never hides the list below.
        const LinkRequestsSection(),
        if (teams.isEmpty)
          EmptyView(
            icon: Icons.groups_outlined,
            title: l10n.myTeamsTitle,
            body: l10n.myTeamsEmpty,
          )
        else
          for (final team in teams)
            Card(
              child: ListTile(
                title: Text(team.name),
                subtitle: team.city == null ? null : Text(team.city!),
                onTap: () => onOpen(team),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: l10n.commonDelete,
                  onPressed: () => onDelete(team),
                ),
              ),
            ),
        if (controller.refreshError != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            teamErrorMessage(context, controller.refreshError!),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
      ],
    );
  }
}
