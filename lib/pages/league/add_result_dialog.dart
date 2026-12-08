import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../components/app_error_message.dart';
import '../../components/breakpoints.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/set_entry_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match.dart';
import '../../services/match_service.dart';
import 'add_result_sets.dart';

/// Widest the result dialog gets on wide screens.
const double _dialogMaxWidth = 560;

/// Opens the set-by-set result dialog (S36, DLG-ADD-RESULT) for [match] of [leagueId].
///
/// Completes with true when the result was saved (the success snackbar is shown here, on a
/// messenger captured before the route opens) and false when the dialog was closed without a save.
/// The caller reloads whatever shows the result.
Future<bool> showAddResultDialog(
  BuildContext context, {
  required MatchService matches,
  required String leagueId,
  required Match match,
}) async {
  final l10n = AppLocalizations.of(context);
  // Captured before the route opens: the success message outlives the dialog.
  final messenger = ScaffoldMessenger.of(context);
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) =>
        AddResultDialog(matches: matches, leagueId: leagueId, match: match),
  );
  if (saved != true) return false;
  const SnackbarService().showSuccessOn(messenger, l10n.resultSaved);
  return true;
}

/// The result dialog: a [Dialog] on wide screens, [Dialog.fullscreen] on phones. The content
/// scrolls; the Cancel and Save actions stay at the bottom.
///
/// The dialog owns its [SetEntryController] and disposes it with its State. Only the state reacts
/// to focus and text; the controller holds the rules (autofill on leave, validation, submit).
class AddResultDialog extends StatefulWidget {
  const AddResultDialog({
    super.key,
    required this.matches,
    required this.leagueId,
    required this.match,
  });

  final MatchService matches;
  final String leagueId;
  final Match match;

  @override
  State<AddResultDialog> createState() => _AddResultDialogState();
}

class _AddResultDialogState extends State<AddResultDialog> {
  late final SetEntryController _entry;
  final List<TextEditingController> _homeText = [];
  final List<TextEditingController> _awayText = [];

  /// Whether a set row has focus; its error is hidden meanwhile.
  final List<bool> _rowFocused = List.filled(setRowCount, false);

  String? _failureText;
  String? _fieldFailureText;

  /// Set once [dispose] starts, so a late focus notification does nothing.
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _entry = SetEntryController(widget.matches, widget.leagueId, widget.match);
    for (final set in _entry.sets) {
      _homeText.add(TextEditingController(text: _textOf(set.home)));
      _awayText.add(TextEditingController(text: _textOf(set.away)));
    }
    _entry.addListener(_syncFields);
  }

  @override
  void dispose() {
    _closing = true;
    _entry.removeListener(_syncFields);
    _entry.dispose();
    for (final text in [..._homeText, ..._awayText]) {
      text.dispose();
    }
    super.dispose();
  }

  static String _textOf(int? value) => value?.toString() ?? '';

  /// Copies the controller's scores into the fields that are not focused (autofill, clear). A
  /// focused row keeps what the user is typing.
  void _syncFields() {
    if (_closing) return;
    for (var index = 0; index < setRowCount; index++) {
      if (_rowFocused[index]) continue;
      final set = _entry.sets[index];
      _setText(_homeText[index], _textOf(set.home));
      _setText(_awayText[index], _textOf(set.away));
    }
  }

  static void _setText(TextEditingController field, String text) {
    if (field.text != text) field.text = text;
  }

  void _onRowFocus(int index, bool focused) {
    if (_closing || !mounted) return;
    setState(() => _rowFocused[index] = focused);
    if (focused) {
      _entry.focusSet(index);
      return;
    }
    // Leaving the row (not moving between its fields) releases the lock, then fills the empty side.
    _entry.blurSet(index);
    _entry.onBlur(index);
  }

  void _clear(int index) {
    _entry.clearSet(index);
    _homeText[index].clear();
    _awayText[index].clear();
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _failureText = null;
      _fieldFailureText = null;
    });
    final result = await _entry.submit();
    if (!mounted) return;
    switch (result) {
      case Ok<Match>():
        Navigator.of(context).pop(true);
      case Err<Match>(:final error):
        setState(() {
          _failureText = appErrorMessage(context, error);
          _fieldFailureText = firstFieldErrorText(l10n, error);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    return ListenableBuilder(
      listenable: _entry,
      builder: (context, _) {
        // Back and the barrier wait for a save in flight, like the other league dialogs.
        return PopScope(
          canPop: !_entry.isSubmitting,
          child: wide
              ? Dialog(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: _dialogMaxWidth,
                      maxHeight: MediaQuery.sizeOf(context).height * 0.9,
                    ),
                    child: _body(context),
                  ),
                )
              : Dialog.fullscreen(child: SafeArea(child: _body(context))),
        );
      },
    );
  }

  Widget _body(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: _content(context),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: _actions(context),
        ),
      ],
    );
  }

  Widget _content(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final when = widget.match.scheduledAt.toLocal();
    final sets = _entry.sets;
    final filledCount = sets
        .where((set) => set.home != null || set.away != null)
        .length;
    final formError = _entry.formError;
    // The error after a submit attempt wins; before it, the hint says what is missing.
    final hint = formError ?? _entry.formHint;
    final enabled = !_entry.matchWon;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.resultDialogTitle, style: textTheme.titleLarge),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          '${widget.match.homeTeam.name} ${l10n.matchVs} '
          '${widget.match.awayTeam.name}',
          style: textTheme.bodyLarge,
        ),
        Text(
          '${DateFormat.yMMMEd(locale).format(when)}, '
          '${DateFormat.Hm(locale).format(when)}',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          '${_entry.homeWins} : ${_entry.awayWins}',
          textAlign: TextAlign.center,
          style: textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          l10n.resultSetsEntered(filledCount),
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              matchErrorText(l10n, hint),
              style: textTheme.bodyMedium?.copyWith(
                color: formError != null
                    ? scheme.error
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        Text(l10n.resultScores, style: textTheme.titleMedium),
        if (!enabled) ...[
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.info_outline,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(l10n.resultLockedHint, style: textTheme.bodySmall),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        for (var index = 0; index < setRowCount; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: AddResultSetRow(
              index: index,
              homeText: _homeText[index],
              awayText: _awayText[index],
              enabled: enabled,
              filled: sets[index].home != null || sets[index].away != null,
              errorText: _visibleSetError(l10n, index),
              onFocusChange: (focused) => _onRowFocus(index, focused),
              onHomeChanged: (text) => _entry.setScore(index, home: text),
              onAwayChanged: (text) => _entry.setScore(index, away: text),
              onClear: () => _clear(index),
            ),
          ),
        if (_failureText case final failure?) ...[
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              [failure, ?_fieldFailureText].join('\n'),
              style: textTheme.bodyMedium?.copyWith(color: scheme.error),
            ),
          ),
        ],
      ],
    );
  }

  /// The set error of [index], or null while that row has focus.
  String? _visibleSetError(AppLocalizations l10n, int index) {
    final code = _entry.setErrors[index];
    if (code == null || _rowFocused[index]) return null;
    return setErrorText(l10n, code, index);
  }

  Widget _actions(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final busy = _entry.isSubmitting;
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        TextButton(
          onPressed: busy ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: _entry.canSave && !busy ? _save : null,
          child: busy
              ? SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    semanticsLabel: l10n.commonLoading,
                  ),
                )
              : Text(l10n.commonSave),
        ),
      ],
    );
  }
}
