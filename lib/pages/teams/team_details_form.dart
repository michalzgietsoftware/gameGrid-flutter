import 'package:flutter/material.dart';

import '../../components/snackbar_service.dart';
import '../../controllers/team_editor_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../domain/validators/team_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team_profile.dart';
import 'team_messages.dart';

/// The details form of the team editor (S97): name, city and description, saved with
/// [TeamEditorController.saveDetails]. A blank city or description clears it. The text fields keep
/// what the manager typed after a save, so the form is built once per team.
class TeamDetailsForm extends StatefulWidget {
  const TeamDetailsForm({
    super.key,
    required this.controller,
    required this.team,
  });

  final TeamEditorController controller;
  final TeamProfile team;

  @override
  State<TeamDetailsForm> createState() => _TeamDetailsFormState();
}

class _TeamDetailsFormState extends State<TeamDetailsForm> {
  late final TextEditingController _name = TextEditingController(
    text: widget.team.name,
  );
  late final TextEditingController _city = TextEditingController(
    text: widget.team.city ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.team.description ?? '',
  );
  bool _saving = false;
  String? _nameError;
  String? _bannerError;

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _saving = true;
      _nameError = null;
      _bannerError = null;
    });
    final result = await widget.controller.saveDetails(
      name: _name.text,
      city: _city.text,
      description: _description.text,
    );
    if (!mounted) return;
    switch (result) {
      case Ok<TeamProfile>():
        setState(() => _saving = false);
        const SnackbarService().showSuccess(context, l10n.teamSaved);
      case Err<TeamProfile>(:final error):
        setState(() {
          _saving = false;
          if (error case Validation(:final fieldErrors)) {
            _nameError = fieldErrors['name'] == TeamFieldCode.tooLong.name
                ? l10n.teamNameTooLong
                : l10n.teamNameRequired;
          } else {
            _bannerError = teamErrorMessage(context, error);
          }
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          enabled: !_saving,
          decoration: InputDecoration(
            labelText: l10n.teamNameLabel,
            errorText: _nameError,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _city,
          enabled: !_saving,
          decoration: InputDecoration(labelText: l10n.teamCityLabel),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _description,
          enabled: !_saving,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(
            labelText: l10n.teamDescriptionLabel,
            helperText: l10n.teamDescriptionHint,
            helperMaxLines: 3,
          ),
        ),
        if (_bannerError != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(_bannerError!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(l10n.commonSave),
          ),
        ),
      ],
    );
  }
}
