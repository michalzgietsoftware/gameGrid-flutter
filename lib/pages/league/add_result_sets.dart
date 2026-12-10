import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../components/test_id.dart';
import '../../controllers/set_entry_controller.dart' show setRowCount;
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/scoring/match_validation.dart';
import '../../domain/scoring/set_rules.dart';
import '../../l10n/generated/app_localizations.dart';

/// One set row of the result dialog (S36): the set label with its clear button, the home and away
/// score fields, and the set error when [errorText] is not null.
///
/// The whole row is one focus scope: [onFocusChange] reports when focus enters or leaves the row,
/// not when it moves between the two fields. The dialog autofills on the leave. The fields show
/// the text of the dialog's controllers; [onHomeChanged] and [onAwayChanged] get the typed text.
class AddResultSetRow extends StatelessWidget {
  const AddResultSetRow({
    super.key,
    required this.index,
    required this.homeText,
    required this.awayText,
    required this.enabled,
    required this.filled,
    required this.errorText,
    required this.onFocusChange,
    required this.onHomeChanged,
    required this.onAwayChanged,
    required this.onClear,
  });

  /// Zero-based index; the label and the field keys use `index + 1`.
  final int index;
  final TextEditingController homeText;
  final TextEditingController awayText;

  /// False once a team has won 3 sets.
  final bool enabled;

  /// True when either side is filled: the clear button is shown.
  final bool filled;

  /// The set error to show, or null (no error, or hidden while the row has focus).
  final String? errorText;

  final ValueChanged<bool> onFocusChange;
  final ValueChanged<String> onHomeChanged;
  final ValueChanged<String> onAwayChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final number = index + 1;
    final scheme = Theme.of(context).colorScheme;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: onFocusChange,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.resultSet(number),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              // The clear button sits inside this row's focus scope, so pressing it is not leaving the
              // row: no autofill runs and the dialog clears the set through clearSet.
              // Reserves the 48 dp target while the set is empty, so the fields do not jump.
              if (filled)
                IconButton(
                  tooltip: l10n.resultClearSet(number),
                  icon: const Icon(Icons.close),
                  onPressed: onClear,
                )
              else
                const SizedBox(width: 48, height: 48),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TestId(
                  'set-$number-home',
                  child: _ScoreField(
                    fieldKey: ValueKey('set-$number-home'),
                    controller: homeText,
                    label: l10n.resultSetHomeScore(number),
                    enabled: enabled,
                    onChanged: onHomeChanged,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TestId(
                  'set-$number-away',
                  child: _ScoreField(
                    fieldKey: ValueKey('set-$number-away'),
                    controller: awayText,
                    label: l10n.resultSetAwayScore(number),
                    enabled: enabled,
                    onChanged: onAwayChanged,
                  ),
                ),
              ),
            ],
          ),
          if (errorText case final text?)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.error),
              ),
            ),
        ],
      ),
    );
  }
}

/// A digits-only score field of 2 characters with the number keyboard.
class _ScoreField extends StatelessWidget {
  const _ScoreField({
    required this.fieldKey,
    required this.controller,
    required this.label,
    required this.enabled,
    required this.onChanged,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    key: fieldKey,
    controller: controller,
    enabled: enabled,
    keyboardType: TextInputType.number,
    textAlign: TextAlign.center,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(2),
    ],
    onChanged: onChanged,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
  );
}

/// Target points of set [index] (0 to 4): 15 for the fifth set, else 25.
int setTargetFor(int index) =>
    index == setRowCount - 1 ? fifthSetTargetPoints : setTargetPoints;

/// Localised text of a set error of set [index] (zero-based).
String setErrorText(AppLocalizations l10n, SetErrorCode code, int index) {
  final target = setTargetFor(index);
  return switch (code) {
    SetErrorCode.equalScores => l10n.setErrorEqual,
    SetErrorCode.belowTarget => l10n.setErrorBelowTarget(target),
    SetErrorCode.leadTooSmall => l10n.setErrorLead,
    SetErrorCode.deuceMustBeTwo => l10n.setErrorDeuce(target - 1),
    SetErrorCode.gap => l10n.setErrorGap,
    SetErrorCode.bothRequired => l10n.setErrorBothRequired,
    SetErrorCode.afterFinished => l10n.setErrorAfterFinished,
  };
}

/// Localised text of a form-level error.
String matchErrorText(AppLocalizations l10n, MatchFormError error) =>
    switch (error) {
      MatchFormError.tooFewSets => l10n.matchErrorTooFew,
      MatchFormError.notFinished => l10n.matchErrorNotFinished,
      MatchFormError.countMismatch => l10n.matchErrorCount,
    };

/// Text of the first field problem in a [Validation] error (the controller maps set errors to
/// `set1`..`set5` and the form error to `message`), or null when the error carries none.
String? firstFieldErrorText(AppLocalizations l10n, AppError error) {
  if (error is! Validation) return null;
  final keys = error.fieldErrors.keys.toList()..sort();
  for (final key in keys) {
    final index = int.tryParse(key.replaceFirst('set', ''));
    final code = SetErrorCode.values.where(
      (c) => c.name == error.fieldErrors[key],
    );
    if (index != null && code.isNotEmpty) {
      return setErrorText(l10n, code.first, index - 1);
    }
  }
  final form = MatchFormError.values.where((e) => e.name == error.message);
  return form.isEmpty ? null : matchErrorText(l10n, form.first);
}
