import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/confirm_dialog.dart';
import '../../controllers/admin_users_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../domain/validators/auth_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/admin_user.dart';

/// Asks the admin to confirm, then sends the selected account a password reset link (S144). The dialog stays
/// open with the message when the server refuses. Returns true when the link was sent.
Future<bool> showSendResetDialog(
  BuildContext context,
  AdminUsersController controller,
  AdminUser user,
) {
  final l10n = AppLocalizations.of(context);
  return showConfirmDialog(
    context,
    title: l10n.adminSendReset,
    message: l10n.adminSendResetConfirm(user.email),
    confirmLabel: l10n.adminSendReset,
    onConfirm: controller.sendPasswordReset,
  );
}

/// The longest full name of a profile (the rule of `admin_update_full_name`).
const int _fullNameMaxLength = 100;

/// The dialog to change the full name of the selected account (S144): required, at most [_fullNameMaxLength]
/// characters (the same rule as the database). Returns true when the name was changed.
Future<bool> showChangeNameDialog(
  BuildContext context,
  AdminUsersController controller,
  AdminUser user,
) async {
  final l10n = AppLocalizations.of(context);
  final done = await showDialog<bool>(
    context: context,
    builder: (_) => _TextActionDialog(
      title: l10n.adminEditFullName,
      label: l10n.adminFullName,
      initialValue: user.fullName ?? '',
      keyboardType: TextInputType.name,
      validate: (l10n, value) {
        final trimmed = value.trim();
        if (trimmed.isEmpty) return l10n.commonRequired(l10n.adminFullName);
        if (trimmed.length > _fullNameMaxLength) {
          return l10n.validationMaxLength100(l10n.adminFullName);
        }
        return null;
      },
      onSubmit: controller.updateFullName,
    ),
  );
  return done ?? false;
}

/// The dialog to change the e-mail of the selected account (S144): a valid address, and the note that the user is
/// signed out everywhere. Returns true when the e-mail was changed.
Future<bool> showChangeEmailDialog(
  BuildContext context,
  AdminUsersController controller,
  AdminUser user,
) async {
  final l10n = AppLocalizations.of(context);
  final done = await showDialog<bool>(
    context: context,
    builder: (_) => _TextActionDialog(
      title: l10n.adminChangeEmail,
      label: l10n.adminNewEmail,
      note: l10n.adminChangeEmailNote,
      initialValue: '',
      keyboardType: TextInputType.emailAddress,
      validate: (l10n, value) => switch (AuthValidators.email(value)) {
        null => null,
        AuthFieldError.emailRequired => l10n.commonRequired(l10n.adminNewEmail),
        _ => l10n.validationEmailInvalid,
      },
      onSubmit: controller.changeEmail,
    ),
  );
  return done ?? false;
}

/// One text field with a note, Cancel and a confirm button. The confirm button shows progress and the dialog
/// cannot be dismissed while the call runs; a refusal keeps the dialog open with the localised message.
class _TextActionDialog extends StatefulWidget {
  const _TextActionDialog({
    required this.title,
    required this.label,
    required this.initialValue,
    required this.keyboardType,
    required this.validate,
    required this.onSubmit,
    this.note,
  });

  final String title;
  final String label;
  final String? note;
  final String initialValue;
  final TextInputType keyboardType;

  /// The message for an invalid [value], or null.
  final String? Function(AppLocalizations l10n, String value) validate;
  final Future<Result<void>> Function(String value) onSubmit;

  @override
  State<_TextActionDialog> createState() => _TextActionDialogState();
}

class _TextActionDialogState extends State<_TextActionDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initialValue,
  );
  bool _pending = false;
  String? _fieldError;
  AppError? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final invalid = widget.validate(AppLocalizations.of(context), _text.text);
    if (invalid != null) {
      setState(() => _fieldError = invalid);
      return;
    }
    setState(() {
      _pending = true;
      _fieldError = null;
      _error = null;
    });
    Result<void> result;
    try {
      result = await widget.onSubmit(_text.text);
    } catch (e) {
      result = Err(Unknown(e));
    }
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final error = _error;
    final note = widget.note;
    return PopScope(
      canPop: !_pending,
      child: AlertDialog(
        title: Text(widget.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (note != null) ...[
              Text(note),
              const SizedBox(height: AppSpacing.md),
            ],
            TextField(
              controller: _text,
              enabled: !_pending,
              autofocus: true,
              keyboardType: widget.keyboardType,
              decoration: InputDecoration(
                labelText: widget.label,
                errorText: _fieldError,
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _errorText(context, error),
                style: TextStyle(color: scheme.error),
              ),
            ],
          ],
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
                : Text(l10n.commonSave),
          ),
        ],
      ),
    );
  }

  /// A field refusal of the server reads like the local validation; anything else is the general message.
  String _errorText(BuildContext context, AppError error) {
    final l10n = AppLocalizations.of(context);
    if (error is Validation) {
      final code = error.fieldErrors['fullName'] ?? error.fieldErrors['email'];
      switch (code) {
        case 'required':
          return l10n.commonRequired(widget.label);
        case 'tooLong':
          return l10n.validationMaxLength100(widget.label);
        case 'invalid':
          return l10n.validationEmailInvalid;
      }
    }
    return appErrorMessage(context, error);
  }
}
