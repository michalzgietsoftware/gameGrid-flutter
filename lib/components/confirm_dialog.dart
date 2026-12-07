import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../domain/app_error.dart';
import '../domain/result.dart';
import '../l10n/generated/app_localizations.dart';
import 'app_error_message.dart';

/// Confirmation dialog. Returns `true` when [onConfirm] succeeded and the dialog closed, `false` on cancel.
///
/// [onConfirm] is awaited with the confirm button showing progress; both buttons are disabled
/// meanwhile and the dialog cannot be dismissed. An [Err] keeps the dialog open with the
/// localised error shown inline, so the user can retry or cancel. The caller reacts to the
/// result (for example a success or error snackbar).
///
/// When [destructive] is true the confirm button uses the error colour and the
/// `commonCannotUndo` line is shown under [message].
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
  bool destructive = false,
  required Future<Result<void>> Function() onConfirm,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _ConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      destructive: destructive,
      onConfirm: onConfirm,
    ),
  );
  return result ?? false;
}

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.destructive,
    required this.onConfirm,
  });

  final String title;
  final String message;
  final String? confirmLabel;
  final bool destructive;
  final Future<Result<void>> Function() onConfirm;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  bool _pending = false;
  AppError? _error;

  Future<void> _confirm() async {
    setState(() {
      _pending = true;
      _error = null;
    });
    final result = await _runConfirm();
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

  /// Runs [_ConfirmDialog.onConfirm]; a thrown exception becomes [Unknown] so the dialog
  /// is never stuck in the pending state.
  Future<Result<void>> _runConfirm() async {
    try {
      return await widget.onConfirm();
    } catch (e) {
      return Err(Unknown(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final error = _error;
    return PopScope(
      canPop: !_pending,
      child: AlertDialog(
        title: Text(widget.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.message),
            if (widget.destructive) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(l10n.commonCannotUndo),
            ],
            if (error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                appErrorMessage(context, error),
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
            onPressed: _pending ? null : _confirm,
            style: widget.destructive
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            child: _pending
                ? const SizedBox(
                    width: AppSpacing.md,
                    height: AppSpacing.md,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(widget.confirmLabel ?? l10n.commonConfirm),
          ),
        ],
      ),
    );
  }
}
