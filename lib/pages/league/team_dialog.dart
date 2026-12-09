import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/breakpoints.dart';
import '../../components/snackbar_service.dart';
import '../../components/test_id.dart';
import '../../controllers/team_form_controller.dart';
import '../../controllers/teams_controller.dart';
import '../../design/tokens.dart';
import '../../domain/validators/team_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team.dart';
import '../auth/auth_error_banner.dart';

/// Widest the team dialog gets on wide screens.
const double _dialogMaxWidth = 480;

/// Opens the add team form (no [team]) or the edit form of [team] (S27): a dialog on wide screens,
/// a bottom sheet on narrow ones. Same layout rules as the create league form (S20).
///
/// Completes with true when the team was saved (the success snackbar is shown here, and [teams]
/// has refreshed). False when the form was closed without a save, including an edit with nothing
/// changed.
Future<bool> showTeamDialog(
  BuildContext context, {
  required TeamsController teams,
  Team? team,
}) async {
  final l10n = AppLocalizations.of(context);
  // Captured before the route opens: the success message outlives the form.
  final messenger = ScaffoldMessenger.of(context);
  final form = _TeamForm(teams: teams, team: team);
  final saved = isWide(context)
      ? await showDialog<bool>(
          context: context,
          builder: (_) => Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _dialogMaxWidth),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: form,
              ),
            ),
          ),
        )
      // Not dismissible by drag or barrier tap while a save may be in flight. Cancel and the back
      // button (blocked while saving) close the sheet.
      : await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          enableDrag: false,
          isDismissible: false,
          builder: (sheetContext) => Padding(
            // Keeps the focused field above the on-screen keyboard.
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: form,
            ),
          ),
        );
  if (saved != true) return false;
  const SnackbarService().showSuccessOn(
    messenger,
    team == null ? l10n.teamAdded : l10n.teamUpdated,
  );
  return true;
}

/// The form. It owns its [TeamFormController] and text fields, so closing the dialog disposes them
/// and the next opening starts from the team (or empty).
class _TeamForm extends StatefulWidget {
  const _TeamForm({required this.teams, this.team});

  final TeamsController teams;
  final Team? team;

  @override
  State<_TeamForm> createState() => _TeamFormState();
}

class _TeamFormState extends State<_TeamForm> {
  late final TeamFormController _controller = TeamFormController(
    widget.teams,
    team: widget.team,
  );
  late final TextEditingController _name = TextEditingController(
    text: widget.team?.name ?? '',
  );
  late final TextEditingController _logo = TextEditingController(
    text: widget.team?.logoUrl ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    _name.dispose();
    _logo.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final outcome = await _controller.submit(
      name: _name.text,
      logoUrl: _logo.text,
    );
    if (!mounted) return;
    switch (outcome) {
      case TeamSubmitOutcome.saved || TeamSubmitOutcome.unchanged:
        Navigator.of(context).pop(outcome == TeamSubmitOutcome.saved);
      case TeamSubmitOutcome.notSent || TeamSubmitOutcome.failed:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // PopScope sits inside the builder so `canPop` follows `isSubmitting` on every notification.
    // It covers the back button and the dialog barrier (both go through maybePop). A save in
    // flight keeps the form open; the fields, button and Cancel are disabled too.
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => PopScope(
        canPop: !_controller.isSubmitting,
        child: _buildForm(context, l10n),
      ),
    );
  }

  Widget _buildForm(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final errors = _controller.fieldErrors;
    final saving = _controller.isSubmitting;
    final banner = _controller.bannerError;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _controller.isEdit
              ? l10n.teamDialogEditTitle
              : l10n.teamDialogAddTitle,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.md),
        if (banner != null) ...[
          AuthErrorBanner(text: appErrorMessage(context, banner)),
          const SizedBox(height: AppSpacing.md),
        ],
        TestId(
          'team-name-input',
          child: TextFormField(
            controller: _name,
            enabled: !saving,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: l10n.teamName,
              errorText: _nameError(l10n, errors.name),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          controller: _logo,
          enabled: !saving,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: l10n.teamLogoUrl,
            errorText: errors.logoUrl == null ? null : l10n.validationLogoUrl,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TestId(
          'add-team-submit',
          child: FilledButton(
            onPressed: saving ? null : _submit,
            child: saving
                ? SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: l10n.commonLoading,
                    ),
                  )
                : Text(l10n.commonSave),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          onPressed: saving ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
      ],
    );
  }

  /// Localised text of a name field error.
  String? _nameError(AppLocalizations l10n, TeamFieldCode? code) =>
      switch (code) {
        null => null,
        TeamFieldCode.required => l10n.teamNameRequired,
        TeamFieldCode.tooLong => l10n.teamNameTooLong,
        TeamFieldCode.duplicate => l10n.teamAlreadyExists,
        TeamFieldCode.invalidUrl => null,
      };
}
