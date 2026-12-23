import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../controllers/statistics_access_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../domain/validators/auth_validators.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/statistics_grant.dart';

/// Opens the add dialog of the statistics access section (S112): an e-mail field and the scope, all
/// matches or one match of the team's linked leagues. Completes with true when the grant was added.
///
/// The e-mail is validated with [AuthValidators.email] (trimmed) before any call. The server answers an
/// unknown address (`statsAccessUserNotFound`) and a person who already reads through a role
/// (`statsAccessAlreadyHasAccess`); both show inline, so the user can correct the address.
Future<bool> showAddStatisticsAccessDialog(
  BuildContext context, {
  required StatisticsAccessController controller,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _AddStatisticsAccessDialog(controller: controller),
  );
  return saved ?? false;
}

enum _Scope { all, oneMatch }

class _AddStatisticsAccessDialog extends StatefulWidget {
  const _AddStatisticsAccessDialog({required this.controller});

  final StatisticsAccessController controller;

  @override
  State<_AddStatisticsAccessDialog> createState() =>
      _AddStatisticsAccessDialogState();
}

class _AddStatisticsAccessDialogState
    extends State<_AddStatisticsAccessDialog> {
  final TextEditingController _email = TextEditingController();
  _Scope _scope = _Scope.all;
  String? _matchId;
  AuthFieldError? _emailError;
  AppError? _error;
  bool _pending = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      !_pending && (_scope == _Scope.all || _matchId != null);

  Future<void> _submit() async {
    if (!_canSubmit) return;
    final fieldError = AuthValidators.email(_email.text);
    setState(() {
      _emailError = fieldError;
      _error = null;
    });
    if (fieldError != null) return;
    setState(() => _pending = true);
    final result = await widget.controller.add(
      email: _email.text,
      matchId: _scope == _Scope.oneMatch ? _matchId : null,
    );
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

  String? _emailErrorText(AppLocalizations l10n) {
    return switch (_emailError) {
      null => null,
      AuthFieldError.emailRequired => l10n.commonRequired(
        l10n.statsAccessEmail,
      ),
      _ => l10n.validationEmailInvalid,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final error = _error;
    final matches = widget.controller.matches;
    return PopScope(
      canPop: !_pending,
      child: AlertDialog(
        title: Text(l10n.statsAccessAdd),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _email,
                enabled: !_pending,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: l10n.statsAccessEmail,
                  errorText: _emailErrorText(l10n),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SegmentedButton<_Scope>(
                segments: [
                  ButtonSegment(
                    value: _Scope.all,
                    label: Text(l10n.statsAccessScopeAll),
                  ),
                  ButtonSegment(
                    value: _Scope.oneMatch,
                    label: Text(l10n.statsAccessScopeMatch),
                  ),
                ],
                selected: {_scope},
                onSelectionChanged: _pending
                    ? null
                    : (selection) => setState(() => _scope = selection.first),
              ),
              if (_scope == _Scope.oneMatch) ...[
                const SizedBox(height: AppSpacing.md),
                if (matches.isEmpty)
                  Text(
                    l10n.statsAccessNoMatches,
                    style: Theme.of(context).textTheme.bodyMedium,
                  )
                else
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _matchId,
                    onChanged: _pending
                        ? null
                        : (value) => setState(() => _matchId = value),
                    items: [
                      for (final StatisticsMatch match in matches)
                        DropdownMenuItem(
                          value: match.id,
                          child: Text(
                            '${match.label} (${match.leagueName})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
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
        ),
        actions: [
          TextButton(
            onPressed: _pending ? null : () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: _canSubmit ? _submit : null,
            child: Text(l10n.statsAccessAdd),
          ),
        ],
      ),
    );
  }
}
