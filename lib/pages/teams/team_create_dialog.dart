import 'package:flutter/material.dart';

import '../../controllers/my_teams_controller.dart';
import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../domain/validators/team_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team_profile.dart';
import 'team_messages.dart';

/// Opens the create team dialog (S97). Completes with the new team, or null when closed without a
/// create. The declaration checkbox must be ticked before Create is enabled.
Future<TeamProfile?> showTeamCreateDialog(
  BuildContext context,
  MyTeamsController controller,
) => showDialog<TeamProfile>(
  context: context,
  builder: (_) => _TeamCreateDialog(controller: controller),
);

class _TeamCreateDialog extends StatefulWidget {
  const _TeamCreateDialog({required this.controller});

  final MyTeamsController controller;

  @override
  State<_TeamCreateDialog> createState() => _TeamCreateDialogState();
}

class _TeamCreateDialogState extends State<_TeamCreateDialog> {
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _description = TextEditingController();
  bool _declared = false;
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

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _saving = true;
      _nameError = null;
      _bannerError = null;
    });
    final result = await widget.controller.create(
      name: _name.text,
      city: _city.text,
      description: _description.text,
    );
    if (!mounted) return;
    switch (result) {
      case Ok<TeamProfile>(:final value):
        Navigator.of(context).pop(value);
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
    return AlertDialog(
      title: Text(l10n.teamCreate),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                enabled: !_saving,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.teamNameLabel,
                  errorText: _nameError,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _city,
                enabled: !_saving,
                decoration: InputDecoration(labelText: l10n.teamCityLabel),
              ),
              const SizedBox(height: 12),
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
              CheckboxListTile(
                value: _declared,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _declared = value ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(l10n.teamDeclarationCheckbox),
              ),
              if (_bannerError != null)
                Text(
                  _bannerError!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: _declared && !_saving ? _submit : null,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
