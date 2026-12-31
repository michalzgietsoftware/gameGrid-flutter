import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/snackbar_service.dart';
import '../../components/test_id.dart';
import '../../controllers/schedule_list_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match.dart';

/// Longest reason (the database checks the same limit).
const int _reasonMaxLength = 500;

/// Opens the owner-only "Clear walkover" dialog of [match] (S160): the owner reads what happens, gives the required
/// reason (stored in the result log as a correction) and confirms ([ScheduleListController.clearWalkover]).
///
/// Completes with true when the walkover was cleared (the success snackbar is shown here, on a messenger captured
/// before the route opens) and false when the dialog was closed without it. A refusal (the next match has a referee,
/// a lock, no right) keeps the dialog open with the message inline. The page checks that the caller is the owner
/// (`LeagueRules.canCorrectResultAsRole`) before it calls this.
Future<bool> showClearWalkoverDialog(
  BuildContext context, {
  required ScheduleListController schedule,
  required Match match,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final cleared = await showDialog<bool>(
    context: context,
    builder: (_) => ClearWalkoverDialog(schedule: schedule, match: match),
  );
  if (cleared != true) return false;
  const SnackbarService().showSuccessOn(messenger, l10n.walkoverCleared);
  return true;
}

/// The clear walkover form: the explanation, a required reason and Cancel / Clear walkover. While the request is in
/// flight the buttons are disabled and the dialog cannot be dismissed.
class ClearWalkoverDialog extends StatefulWidget {
  const ClearWalkoverDialog({
    super.key,
    required this.schedule,
    required this.match,
  });

  final ScheduleListController schedule;
  final Match match;

  @override
  State<ClearWalkoverDialog> createState() => _ClearWalkoverDialogState();
}

class _ClearWalkoverDialogState extends State<ClearWalkoverDialog> {
  final TextEditingController _reason = TextEditingController();
  bool _pending = false;
  String? _reasonError;
  String? _failure;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_pending) return;
    final l10n = AppLocalizations.of(context);
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      setState(() => _reasonError = l10n.correctResultReasonRequired);
      return;
    }
    setState(() {
      _pending = true;
      _reasonError = null;
      _failure = null;
    });
    final result = await widget.schedule.clearWalkover(widget.match.id, reason);
    if (!mounted) return;
    switch (result) {
      case Ok<Match>():
        Navigator.of(context).pop(true);
      case Err<Match>(:final error):
        setState(() {
          _pending = false;
          _failure = appErrorMessage(context, error);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_pending,
      child: AlertDialog(
        title: Text(l10n.walkoverClearTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.walkoverClearBody, style: theme.textTheme.bodyMedium),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _reason,
                maxLength: _reasonMaxLength,
                enabled: !_pending,
                decoration: InputDecoration(
                  labelText: l10n.correctResultReason,
                  errorText: _reasonError,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) {
                  if (_reasonError != null) setState(() => _reasonError = null);
                },
              ),
              if (_failure != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _failure!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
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
          TestId(
            'walkover-clear-confirm',
            child: FilledButton(
              onPressed: _pending ? null : _confirm,
              child: Text(l10n.walkoverClearAction),
            ),
          ),
        ],
      ),
    );
  }
}
