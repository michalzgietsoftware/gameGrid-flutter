import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../components/app_error_message.dart';
import '../../controllers/league_start_date_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league.dart';
import '../auth/auth_error_banner.dart';

/// Widest the start date dialog gets (same as the create league dialog, S20).
const double _dialogMaxWidth = 480;

/// Opens the start date dialog (S132) for a PLANNED league. Completes with the updated league, or null
/// when it was closed without a save. [now] is the clock for the day checks (tests pass a fixed one).
Future<League?> showStartDateDialog(
  BuildContext context, {
  required LeagueStartDateController controller,
  required League league,
  DateTime Function()? now,
}) {
  return showDialog<League>(
    context: context,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _dialogMaxWidth),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: _StartDateForm(
            controller: controller,
            league: league,
            clock: now ?? DateTime.now,
          ),
        ),
      ),
    ),
  );
}

class _StartDateForm extends StatefulWidget {
  const _StartDateForm({
    required this.controller,
    required this.league,
    required this.clock,
  });

  final LeagueStartDateController controller;
  final League league;
  final DateTime Function() clock;

  @override
  State<_StartDateForm> createState() => _StartDateFormState();
}

class _StartDateFormState extends State<_StartDateForm> {
  late DateTime _day = _dayOf(widget.league.startDate.toLocal());
  AppError? _error;

  DateTime get _today => _dayOf(widget.clock());

  Future<void> _pickDate() async {
    final today = _today;
    final picked = await showDatePicker(
      context: context,
      // The picker asserts initialDate >= firstDate; the saved day may be in the past.
      initialDate: _day.isBefore(today) ? today : _day,
      firstDate: today,
      lastDate: DateTime(today.year + 10, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _day = _dayOf(picked);
      _error = null;
    });
  }

  Future<void> _save() async {
    final result = await widget.controller.updateStartDate(widget.league, _day);
    if (!mounted) return;
    switch (result) {
      case Ok<League>(:final value):
        Navigator.of(context).pop(value);
      case Err<League>(:final error):
        setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    // PopScope follows isSaving on every notification: back and barrier wait for the save.
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final saving = widget.controller.isSaving;
        final error = _error;
        final dayError = error is Validation
            ? l10n.validationStartDatePast
            : null;
        return PopScope(
          canPop: !saving,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.startDateDialogTitle,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.md),
              if (error != null && error is! Validation) ...[
                AuthErrorBanner(text: appErrorMessage(context, error)),
                const SizedBox(height: AppSpacing.md),
              ],
              InkWell(
                onTap: saving ? null : _pickDate,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l10n.createLeagueStartDate,
                    errorText: dayError,
                    suffixIcon: const Icon(Icons.calendar_today),
                  ),
                  child: Text(DateFormat.yMMMd(locale).format(_day)),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(l10n.startDateDialogHint, style: theme.textTheme.bodySmall),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: saving ? null : _save,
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
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: saving ? null : () => Navigator.of(context).pop(),
                child: Text(l10n.commonCancel),
              ),
            ],
          ),
        );
      },
    );
  }
}

DateTime _dayOf(DateTime value) => DateTime(value.year, value.month, value.day);
