import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_dependencies.dart';
import '../../controllers/staff_link_controller.dart';
import '../../controllers/team_editor_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../domain/consent_texts.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team_person.dart';
import 'staff_link_dialog.dart';
import 'team_messages.dart';

/// Oldest age the form accepts; the birth year is computed from the age and must stay in range.
const int _maxAge = 120;

/// Opens the add person form ([person] null) or the edit form of [person] (S97). Completes with true
/// when the person was saved; the caller shows the success snackbar. [staffLinks] adds the statistician
/// actions (S109) to the edit form of a statistician entry.
Future<bool> showPersonFormDialog(
  BuildContext context,
  TeamEditorController controller, {
  TeamPerson? person,
  StaffLinkController? staffLinks,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _PersonFormDialog(
      controller: controller,
      person: person,
      staffLinks: staffLinks,
    ),
  );
  return saved ?? false;
}

class _PersonFormDialog extends StatefulWidget {
  const _PersonFormDialog({
    required this.controller,
    this.person,
    this.staffLinks,
  });

  final TeamEditorController controller;
  final TeamPerson? person;
  final StaffLinkController? staffLinks;

  @override
  State<_PersonFormDialog> createState() => _PersonFormDialogState();
}

class _PersonFormDialogState extends State<_PersonFormDialog> {
  late final TextEditingController _first = TextEditingController(
    text: widget.person?.firstName ?? '',
  );
  late final TextEditingController _last = TextEditingController(
    text: widget.person?.lastName ?? '',
  );
  late final TextEditingController _alias = TextEditingController(
    text: widget.person?.alias ?? '',
  );
  late final TextEditingController _height = TextEditingController(
    text: widget.person?.heightCm?.toString() ?? '',
  );
  late final TextEditingController _age = TextEditingController(
    text: _ageOf(widget.person?.birthYear)?.toString() ?? '',
  );
  late final TextEditingController _jersey = TextEditingController(
    text: widget.person?.jerseyNumber?.toString() ?? '',
  );
  late final Set<TeamRole> _roles = {...?widget.person?.roles};
  late VolleyballPosition? _position = widget.person?.position;
  late PersonGender? _gender = widget.person?.gender;
  late bool _isMinor = widget.person?.isMinor ?? false;
  late bool _consent = widget.person?.publicConsentAt != null;
  bool _saving = false;
  List<String> _messages = const [];
  String? _bannerError;

  bool get _isPlayer => _roles.contains(TeamRole.player);

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _alias.dispose();
    _height.dispose();
    _age.dispose();
    _jersey.dispose();
    super.dispose();
  }

  static int? _ageOf(int? birthYear) =>
      birthYear == null ? null : DateTime.now().year - birthYear;

  /// The age typed in the form, or null when blank or not a number in range.
  int? get _typedAge {
    final value = int.tryParse(_age.text.trim());
    return value == null || value < 0 || value > _maxAge ? null : value;
  }

  /// True when the typed age makes the person a minor (`minor_age_threshold`, S90 D5).
  bool get _ageMinor {
    final age = _typedAge;
    if (age == null) return false;
    return widget.controller.isMinorFor(
      TeamPersonInput(
        firstName: '',
        lastName: '',
        birthYear: DateTime.now().year - age,
      ),
      currentYear: DateTime.now().year,
    );
  }

  void _toggleRole(TeamRole role, bool on) {
    setState(() {
      if (on) {
        _roles.add(role);
      } else {
        _roles.remove(role);
        // A captain is a player: leaving the player role drops the captain too.
        if (role == TeamRole.player) _roles.remove(TeamRole.captain);
      }
    });
  }

  /// The input of the form, or null when a number or age is not valid. The messages of the broken
  /// fields are added to [errors].
  TeamPersonInput? _buildInput(AppLocalizations l10n, List<String> errors) {
    final heightText = _height.text.trim();
    final height = int.tryParse(heightText);
    if (heightText.isNotEmpty && height == null) {
      errors.add(l10n.rosterErrorHeight);
    }
    final jerseyText = _jersey.text.trim();
    final jersey = int.tryParse(jerseyText);
    if (_isPlayer && jerseyText.isNotEmpty && jersey == null) {
      errors.add(l10n.rosterErrorJerseyRange);
    }
    final ageText = _age.text.trim();
    if (ageText.isNotEmpty && _typedAge == null) {
      errors.add(l10n.rosterErrorBirthYear);
    }
    if (errors.isNotEmpty) return null;
    final age = _typedAge;
    final alias = _alias.text.trim();
    return TeamPersonInput(
      firstName: _first.text.trim(),
      lastName: _last.text.trim(),
      alias: alias.isEmpty ? null : alias,
      heightCm: height,
      gender: _gender,
      birthYear: age == null ? null : DateTime.now().year - age,
      isMinor: _isMinor,
      roles: [
        for (final role in TeamRole.values)
          if (_roles.contains(role)) role,
      ],
      jerseyNumber: _isPlayer ? jersey : null,
      position: _isPlayer ? _position : null,
      publicConsent: _consent,
      consentTextVersion: _consent ? PublicConsentText.version : null,
    );
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final errors = <String>[];
    final input = _buildInput(l10n, errors);
    if (input == null) {
      setState(() => _messages = errors);
      return;
    }
    final validation = widget.controller.validate(
      input,
      editingId: widget.person?.id,
    );
    if (!validation.isValid) {
      setState(() {
        _messages = {
          for (final rule in validation.violations)
            rosterRuleMessage(l10n, rule, jerseyNumber: input.jerseyNumber),
        }.toList();
      });
      return;
    }
    setState(() {
      _saving = true;
      _messages = const [];
      _bannerError = null;
    });
    final result = await widget.controller.savePerson(
      input,
      editingId: widget.person?.id,
    );
    if (!mounted) return;
    switch (result) {
      case Ok<TeamPerson>():
        Navigator.of(context).pop(true);
      case Err<TeamPerson>(:final error):
        setState(() {
          _saving = false;
          _bannerError = teamErrorMessage(
            context,
            error,
            jerseyNumber: input.jerseyNumber,
          );
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final minor = _isMinor || _ageMinor;
    final errorStyle = TextStyle(color: theme.colorScheme.error);
    return AlertDialog(
      title: Text(
        widget.person == null
            ? l10n.teamPersonAddTitle
            : l10n.teamPersonEditTitle,
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _first,
                enabled: !_saving,
                decoration: InputDecoration(labelText: l10n.personFirstName),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _last,
                enabled: !_saving,
                decoration: InputDecoration(labelText: l10n.personLastName),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _alias,
                enabled: !_saving,
                decoration: InputDecoration(labelText: l10n.personAlias),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _height,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(labelText: l10n.personHeight),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<PersonGender?>(
                initialValue: _gender,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.personGender),
                items: [
                  const DropdownMenuItem<PersonGender?>(
                    child: SizedBox.shrink(),
                  ),
                  for (final gender in PersonGender.values)
                    DropdownMenuItem<PersonGender?>(
                      value: gender,
                      child: Text(genderLabel(l10n, gender)),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _gender = value),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _age,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: l10n.personAge,
                  helperText: _ageMinor && !_isMinor
                      ? l10n.personMinorByAge
                      : null,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(l10n.personRoles, style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final role in TeamRole.values)
                    FilterChip(
                      label: Text(teamRoleLabel(l10n, role)),
                      selected: _roles.contains(role),
                      // A captain is a player: the chip needs the player role first.
                      onSelected:
                          _saving || (role == TeamRole.captain && !_isPlayer)
                          ? null
                          : (on) => _toggleRole(role, on),
                    ),
                ],
              ),
              if (_isPlayer) ...[
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _jersey,
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: l10n.personJerseyNumber,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<VolleyballPosition>(
                  initialValue: _position,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.personPosition),
                  items: [
                    for (final position in VolleyballPosition.values)
                      DropdownMenuItem<VolleyballPosition>(
                        value: position,
                        child: Text(positionLabel(l10n, position)),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _position = value),
                ),
              ],
              CheckboxListTile(
                value: _isMinor,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(l10n.personIsMinor),
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _isMinor = value ?? false),
              ),
              CheckboxListTile(
                value: _consent && !minor,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(l10n.personPublicConsent),
                // Minors are never public (S90 D5): the box is off and locked for them.
                onChanged: _saving || minor
                    ? null
                    : (value) => setState(() => _consent = value ?? false),
              ),
              if (widget.person case final person?
                  when widget.staffLinks != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: StaffLinkActions(
                    controller: widget.staffLinks!,
                    person: person,
                    teamName: widget.controller.team?.name ?? '',
                    siteUrl: Dependencies.of(context).siteUrl,
                    onLinked: () => widget.controller.refreshRoster(),
                  ),
                ),
              for (final message in _messages) Text(message, style: errorStyle),
              if (_bannerError != null) Text(_bannerError!, style: errorStyle),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
