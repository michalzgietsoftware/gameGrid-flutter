import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/breakpoints.dart';
import '../../components/snackbar_service.dart';
import '../../components/test_id.dart';
import '../../controllers/team_form_controller.dart';
import '../../controllers/team_search_controller.dart';
import '../../controllers/teams_controller.dart';
import '../../design/tokens.dart';
import '../../domain/validators/team_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team.dart';
import '../../models/team_profile_suggestion.dart';
import '../../services/team_link_service.dart';
import '../auth/auth_error_banner.dart';
import 'team_suggestions.dart';

/// Widest the team dialog gets on wide screens.
const double _dialogMaxWidth = 480;

/// What a saved form hands back to [showTeamDialog]: the link outcome of a suggestion pick (null
/// without a pick).
class _SaveResult {
  const _SaveResult({this.linkOutcome});

  final TeamLinkOutcome? linkOutcome;
}

/// Opens the add team form (no [team]) or the edit form of [team] (S27): a dialog on wide screens,
/// a bottom sheet on narrow ones. Same layout rules as the create league form (S20).
///
/// [links] (S98, add mode only) turns on the type-ahead suggestions under the name field. Without it the
/// dialog has no search. Picking a suggestion adds the entry and its link request in one call (S140); the
/// snackbar after the save shows linked at once (the team has no manager) or the normal added text when
/// the request waits for the manager. A refused request saves nothing and the form shows the error.
///
/// Completes with true when the team was saved (the snackbar is shown here, and [teams] has
/// refreshed). False when the form was closed without a save, including an edit with nothing changed.
Future<bool> showTeamDialog(
  BuildContext context, {
  required TeamsController teams,
  Team? team,
  TeamLinkService? links,
}) async {
  // Captured before the route opens: the success message outlives the form.
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final form = _TeamForm(teams: teams, team: team, links: links);
  final result = isWide(context)
      ? await showDialog<_SaveResult>(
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
      : await showModalBottomSheet<_SaveResult>(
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
  if (result == null) return false;
  const SnackbarService().showSuccessOn(
    messenger,
    result.linkOutcome == TeamLinkOutcome.linkedNow
        ? l10n.teamLinkedNoManager
        : team == null
        ? l10n.teamAdded
        : l10n.teamUpdated,
  );
  return true;
}

/// The form. It owns its [TeamFormController], [TeamSearchController] and text fields, so closing the
/// dialog disposes them and the next opening starts from the team (or empty).
class _TeamForm extends StatefulWidget {
  const _TeamForm({required this.teams, this.team, this.links});

  final TeamsController teams;
  final Team? team;
  final TeamLinkService? links;

  @override
  State<_TeamForm> createState() => _TeamFormState();
}

class _TeamFormState extends State<_TeamForm> {
  late final TeamFormController _controller = TeamFormController(
    widget.teams,
    team: widget.team,
    links: widget.links,
  );
  late final TextEditingController _name = TextEditingController(
    text: widget.team?.name ?? '',
  );
  late final TextEditingController _logo = TextEditingController(
    text: widget.team?.logoUrl ?? '',
  );

  /// Suggestions (S98): add mode with a link service only.
  TeamSearchController? _search;

  /// The suggestion picked from the list; cleared by any edit of the name.
  TeamProfileSuggestion? _pick;

  /// Whether the suggestion list is shown: on while typing, off after a pick or the new-team row.
  bool _listOpen = true;

  @override
  void initState() {
    super.initState();
    final links = widget.links;
    if (links != null && widget.team == null) {
      _search = TeamSearchController(links);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _search?.dispose();
    _name.dispose();
    _logo.dispose();
    super.dispose();
  }

  /// Any typed change drops the picked suggestion and feeds the search.
  void _onNameChanged(String text) {
    _search?.onQueryChanged(text);
    setState(() {
      _pick = null;
      _listOpen = true;
    });
  }

  /// Fills the name with the picked team and remembers it for the save.
  void _pickSuggestion(TeamProfileSuggestion suggestion) {
    _name.text = suggestion.name;
    _search?.clear();
    setState(() {
      _pick = suggestion;
      _listOpen = false;
    });
  }

  /// Whether the suggestion list is on screen: open, with enough typed letters for a search, not
  /// saving. Enter in the name field follows the list only then (S164).
  bool get _suggestionsShown =>
      _search != null &&
      _listOpen &&
      !_controller.isSubmitting &&
      _name.text.trim().length >= TeamSearchController.minLength;

  /// Enter in the name field (S164). With the list shown, Enter does what a tap on its first row
  /// does: keeps the typed name as a new team, and saves. With the list closed it moves to the logo
  /// field, as before.
  void _onNameEditingComplete() {
    if (_suggestionsShown) {
      _chooseNewTeam();
      _submit();
    } else {
      FocusScope.of(context).nextFocus();
    }
  }

  /// The first row: keeps the typed name as a new team.
  void _chooseNewTeam() {
    _search?.clear();
    setState(() {
      _pick = null;
      _listOpen = false;
    });
  }

  Future<void> _submit() async {
    final outcome = await _controller.submit(
      name: _name.text,
      logoUrl: _logo.text,
      suggestion: _pick,
    );
    if (!mounted) return;
    switch (outcome) {
      case TeamSubmitOutcome.saved:
        Navigator.of(context)
            .pop(_SaveResult(linkOutcome: _controller.linkOutcome));
      case TeamSubmitOutcome.unchanged:
        Navigator.of(context).pop();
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
            // Focused when the dialog opens, for add and edit (S164).
            autofocus: true,
            textInputAction: TextInputAction.next,
            onEditingComplete: _onNameEditingComplete,
            onChanged: _onNameChanged,
            decoration: InputDecoration(
              labelText: l10n.teamName,
              errorText: _nameError(l10n, errors.name),
            ),
          ),
        ),
        if (_search != null) ..._suggestionArea(saving),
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
          onPressed: saving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
      ],
    );
  }

  /// The suggestion list under the name field (S98). Empty while the list is closed or saving.
  List<Widget> _suggestionArea(bool saving) {
    final search = _search!;
    if (!_listOpen || saving) return const [];
    return [
      const SizedBox(height: AppSpacing.xs),
      ListenableBuilder(
        listenable: search,
        builder: (context, _) => TeamSuggestions(
          query: _name.text.trim(),
          suggestions: search.suggestions.value,
          onPick: _pickSuggestion,
          onNewTeam: _chooseNewTeam,
        ),
      ),
    ];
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
