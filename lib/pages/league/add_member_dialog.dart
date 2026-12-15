import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../controllers/members_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../domain/validators/auth_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league_member.dart';

/// Opens the add member dialog (S123, owner only): an e-mail field and the role (admin by default, or
/// viewer). Completes with true when the member was added (the page's list has reloaded), false when
/// the dialog was closed.
Future<bool> showAddMemberDialog(
  BuildContext context, {
  required MembersController members,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _AddMemberDialog(members: members),
  );
  return saved ?? false;
}

/// The dialog owns its text field and role choice. Validation is the domain rule (`AuthValidators.email`,
/// trimmed); the service error is shown inline, so the user can correct the address and retry.
class _AddMemberDialog extends StatefulWidget {
  const _AddMemberDialog({required this.members});

  final MembersController members;

  @override
  State<_AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends State<_AddMemberDialog> {
  final TextEditingController _email = TextEditingController();
  LeagueRole _role = LeagueRole.admin;
  AuthFieldError? _emailError;
  AppError? _error;
  bool _pending = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_pending) return;
    final fieldError = AuthValidators.email(_email.text);
    setState(() {
      _emailError = fieldError;
      _error = null;
    });
    if (fieldError != null) return;
    setState(() => _pending = true);
    final result = await _run();
    if (!mounted) return;
    switch (result) {
      case Ok():
        Navigator.of(context).pop(true);
      case Err(:final error):
        setState(() {
          _pending = false;
          _error = error;
        });
    }
  }

  /// A thrown exception becomes [Unknown] so the dialog never stays pending.
  Future<Result<void>> _run() async {
    try {
      return await widget.members.add(_email.text, _role);
    } catch (e) {
      return Err(Unknown(e));
    }
  }

  String? _emailErrorText(AppLocalizations l10n) {
    return switch (_emailError) {
      null => null,
      AuthFieldError.emailRequired => l10n.commonRequired(l10n.membersAddEmail),
      _ => l10n.validationEmailInvalid,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final error = _error;
    return PopScope(
      canPop: !_pending,
      child: AlertDialog(
        title: Text(l10n.membersAdd),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _email,
                enabled: !_pending,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: l10n.membersAddEmail,
                  errorText: _emailErrorText(l10n),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                l10n.membersAddRole,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              SegmentedButton<LeagueRole>(
                segments: [
                  ButtonSegment(
                    value: LeagueRole.admin,
                    label: Text(l10n.roleAdmin),
                  ),
                  ButtonSegment(
                    value: LeagueRole.viewer,
                    label: Text(l10n.roleViewer),
                  ),
                ],
                selected: {_role},
                onSelectionChanged: _pending
                    ? null
                    : (selection) => setState(() => _role = selection.first),
              ),
              if (error != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  appErrorMessage(context, error),
                  style: TextStyle(color: scheme.error),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _pending ? null : () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: _pending ? null : _submit,
            child: _pending
                ? const SizedBox(
                    width: AppSpacing.md,
                    height: AppSpacing.md,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.membersAdd),
          ),
        ],
      ),
    );
  }
}
