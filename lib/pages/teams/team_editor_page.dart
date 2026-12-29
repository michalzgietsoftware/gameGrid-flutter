import 'package:flutter/material.dart';

import '../../app_dependencies.dart';
import '../../components/app_scaffold.dart';
import '../../components/confirm_dialog.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/page_heading.dart';
import '../../components/policy_link.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/staff_link_controller.dart';
import '../../controllers/statistics_access_controller.dart';
import '../../controllers/team_editor_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team_person.dart';
import '../../router/routes.dart';
import 'person_form_dialog.dart';
import 'roster_person_tile.dart';
import 'statistics_access_section.dart';
import 'team_details_form.dart';
import 'team_messages.dart';
import '../../design/tonal_button_style.dart';

/// Team editor (S97, `/teams/:teamId/manage`): the team details and the roster, players and staff.
///
/// The controller is created in State from [Dependencies] for [teamProfileId] and loaded on each
/// visit. A person is added or edited in [showPersonFormDialog]; a delete is confirmed here first.
class TeamEditorPage extends StatefulWidget {
  const TeamEditorPage({super.key, required this.teamProfileId});

  final String teamProfileId;

  @override
  State<TeamEditorPage> createState() => _TeamEditorPageState();
}

class _TeamEditorPageState extends State<TeamEditorPage> {
  bool _initialised = false;
  late TeamEditorController _controller;
  late StaffLinkController _staffLinks;
  StatisticsAccessController? _statisticsAccess;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialised) return;
    _initialised = true;
    final deps = Dependencies.of(context);
    // bootstrapApp and the test helper always wire both services.
    _controller = TeamEditorController(
      widget.teamProfileId,
      deps.teamProfiles!,
      deps.teamRoster!,
      deps.remoteConfig!,
    )..load();
    _staffLinks = StaffLinkController(deps.teamRoster!);
    // The statistics access section (S112) is left out without the statistics access service.
    final statisticsAccess = deps.statisticsAccess;
    if (statisticsAccess != null) {
      _statisticsAccess = StatisticsAccessController(
        widget.teamProfileId,
        statisticsAccess,
        currentUserId: deps.session.user?.id,
      )..load();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _staffLinks.dispose();
    _statisticsAccess?.dispose();
    super.dispose();
  }

  Future<void> _addPerson() async {
    final l10n = AppLocalizations.of(context);
    final saved = await showPersonFormDialog(context, _controller);
    if (!saved || !mounted) return;
    const SnackbarService().showSuccess(context, l10n.personSaved);
  }

  Future<void> _editPerson(TeamPerson person) async {
    final l10n = AppLocalizations.of(context);
    final saved = await showPersonFormDialog(
      context,
      _controller,
      person: person,
      staffLinks: _staffLinks,
    );
    // A statistician link made in the form changes the roster outside the editor's saves (S109).
    await _controller.refreshRoster();
    if (!saved || !mounted) return;
    const SnackbarService().showSuccess(context, l10n.personSaved);
  }

  /// Confirms, then deletes the person. The result of the call is shown here.
  Future<void> _deletePerson(TeamPerson person) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: '${person.firstName} ${person.lastName}',
      message: l10n.personDeleteConfirm,
      confirmLabel: l10n.commonDelete,
      destructive: true,
      onConfirm: () async => const Ok<void>(null),
    );
    if (!confirmed || !mounted) return;
    final result = await _controller.deletePerson(person.id);
    if (!mounted) return;
    final snackbar = const SnackbarService();
    switch (result) {
      case Ok<void>():
        snackbar.showSuccess(context, l10n.personDeleted);
      case Err<void>(:final error):
        snackbar.showError(context, teamErrorMessage(context, error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final team = _controller.team;
        return AppScaffold(
          title: team?.name ?? l10n.myTeamsTitle,
          backPath: Routes.myTeams,
          body: switch (_controller.state) {
            ViewState.idle || ViewState.loading => const LoadingView(),
            ViewState.error => ErrorView(
              error: _controller.error!,
              onRetry: _controller.load,
            ),
            ViewState.ready => ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                PageHeading(team?.name ?? l10n.myTeamsTitle),
                const SizedBox(height: AppSpacing.md),
                Text(
                  l10n.teamDetailsTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                TeamDetailsForm(
                  key: ValueKey(team?.id),
                  controller: _controller,
                  team: team!,
                ),
                const SizedBox(height: AppSpacing.lg),
                _RosterSection(
                  title: l10n.teamRosterPlayers,
                  people: _controller.players,
                  onEdit: _editPerson,
                  onDelete: _deletePerson,
                ),
                const SizedBox(height: AppSpacing.lg),
                _RosterSection(
                  title: l10n.teamRosterStaff,
                  people: _controller.staff,
                  onEdit: _editPerson,
                  onDelete: _deletePerson,
                  staffView: true,
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton.tonal(
                  style: tonalButtonStyle(context),
                  onPressed: _addPerson,
                  child: Text(l10n.teamPersonAdd),
                ),
                if (_statisticsAccess case final access?) ...[
                  const SizedBox(height: AppSpacing.lg),
                  StatisticsAccessSection(controller: access),
                ],
                const SizedBox(height: AppSpacing.md),
                Text(
                  l10n.teamDataNotice,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const PolicyLink(),
                if (_controller.refreshError != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    teamErrorMessage(context, _controller.refreshError!),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          },
        );
      },
    );
  }
}

class _RosterSection extends StatelessWidget {
  const _RosterSection({
    required this.title,
    required this.people,
    required this.onEdit,
    required this.onDelete,
    this.staffView = false,
  });

  final String title;
  final List<TeamPerson> people;
  final ValueChanged<TeamPerson> onEdit;
  final ValueChanged<TeamPerson> onDelete;

  /// The Staff list (S136): tiles show the staff roles only.
  final bool staffView;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$title (${people.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final person in people)
          RosterPersonTile(
            key: ValueKey(person.id),
            person: person,
            onEdit: () => onEdit(person),
            onDelete: () => onDelete(person),
            staffView: staffView,
          ),
      ],
    );
  }
}
