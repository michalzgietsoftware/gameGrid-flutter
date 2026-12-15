import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../domain/scoring/autofill.dart';
import '../domain/scoring/match_validation.dart';
import '../domain/scoring/set_draft.dart';
import '../domain/scoring/set_rules.dart';
import '../models/match.dart';
import '../models/result_input.dart';
import '../models/set_scores.dart';
import '../services/match_service.dart';

/// Number of set rows in the result form (always five, legacy DLG-ADD-RESULT).
const int setRowCount = 5;

/// State and submit of the "Add match result" form (S36, DLG-ADD-RESULT). Pages forward the field
/// edits and show the errors; no logic in views.
///
/// One controller per opening of the dialog. The five [SetDraft]s start from the match's stored
/// set scores (parity: a finished match can be corrected). Validation runs on every change through
/// `validateMatch`; the derived sets won are the score sent on submit.
///
/// Once one team has won 3 sets every set is disabled ([isSetEnabled] is false); [clearSet] on a
/// filled set re-enables the form. The lock counts only complete, valid sets outside the focused
/// row ([focusSet] / [blurSet]), so a set being typed never locks itself and stays editable.
///
/// [setErrors] are always reported; the page hides the error of the field that has focus.
/// [formError] is reported only after the first [submit] attempt.
///
/// [submit] while a submit is in flight returns the same pending result and makes no second call.
/// Notifications after [dispose] are dropped.
class SetEntryController extends ChangeNotifier {
  SetEntryController(this._matches, this.leagueId, this.match)
    : _sets = _preloadSets(match);

  final MatchService _matches;
  final String leagueId;
  final Match match;

  final List<SetDraft> _sets;
  bool _submitAttempted = false;

  /// The set row that has focus, or null (see [focusSet]).
  int? _focusedSet;
  Future<Result<Match>>? _inFlight;
  bool _disposed = false;

  /// The five set rows, index 0 is set 1 and index 4 is the fifth set (read-only view).
  List<SetDraft> get sets => List.unmodifiable(_sets);

  MatchValidation get _validation => validateMatch(_sets);

  /// Sets won by the home team (live preview).
  int get homeWins => _validation.homeWins;

  /// Sets won by the away team (live preview).
  int get awayWins => _validation.awayWins;

  /// True once one team has won 3 sets, counting only complete valid sets outside the focused row.
  /// Save and [canSave] are not affected: they use `validateMatch` on every set.
  bool get matchWon =>
      _lockWins(home: true) == 3 || _lockWins(home: false) == 3;

  /// Sets won by one side for the lock: complete and valid sets, skipping the focused row.
  int _lockWins({required bool home}) {
    var wins = 0;
    for (var index = 0; index < _sets.length; index++) {
      if (index == _focusedSet) continue;
      final set = _sets[index];
      final homeScore = set.home;
      final awayScore = set.away;
      if (homeScore == null || awayScore == null) continue;
      if (validateSet(
            homeScore,
            awayScore,
            isFifthSet: index == setRowCount - 1,
          ) !=
          null) {
        continue;
      }
      if (home ? homeScore > awayScore : awayScore > homeScore) wins++;
    }
    return wins;
  }

  /// Marks set [index] as focused. The focused row is never disabled by the lock, because it is not
  /// counted toward it.
  void focusSet(int index) {
    _focusedSet = index;
    _notify();
  }

  /// Clears the focus of set [index] (the row lost focus). The lock is counted again from here.
  void blurSet(int index) {
    if (_focusedSet != index) return;
    _focusedSet = null;
    _notify();
  }

  /// Whether the fields of set [index] accept input. Every set is disabled once [matchWon] is true.
  bool isSetEnabled(int index, bool homeSide) => !matchWon;

  /// True when the form is valid: [setErrors] and [formError] are both empty.
  bool get canSave => _validation.isValid;

  /// True while a submit is in flight.
  bool get isSubmitting => _inFlight != null;

  /// Error per set index (0 to 4), always reported. The page hides the error of a focused field.
  Map<int, SetErrorCode> get setErrors => _validation.setErrors;

  /// Form-level error, or null. Null until the first [submit] attempt.
  MatchFormError? get formError =>
      _submitAttempted ? _validation.formError : null;

  /// Why the form is not valid yet, shown as a hint as soon as one set is filled (no submit attempt
  /// needed). Null when no set is filled or set errors take precedence.
  MatchFormError? get formHint =>
      _sets.any((set) => set.home != null || set.away != null)
      ? _validation.formError
      : null;

  /// Sets one or both sides of set [index] from typed text. Non-digits are dropped and the value is
  /// clamped to 99; an empty text clears that side. A side that is not enabled is ignored, and a
  /// side not passed (null) keeps its value.
  void setScore(int index, {String? home, String? away}) {
    final current = _sets[index];
    var newHome = current.home;
    var newAway = current.away;
    if (home != null && isSetEnabled(index, true)) {
      newHome = _parseInput(home);
    }
    if (away != null && isSetEnabled(index, false)) {
      newAway = _parseInput(away);
    }
    _sets[index] = SetDraft(home: newHome, away: newAway);
    _notify();
  }

  /// Focus left set [index]: fills the empty side (see `autofill`). Ignored while disabled.
  void onBlur(int index) {
    if (!isSetEnabled(index, true)) return;
    _sets[index] = autofill(_sets[index], index);
    _notify();
  }

  /// Empties set [index] (the X button). Clearing re-enables the form after 3 sets.
  void clearSet(int index) {
    _sets[index] = const SetDraft();
    _notify();
  }

  /// Validates and enters the result. An invalid form makes no service call, sets the attempt flag
  /// (so [formError] shows) and returns `Err(Validation)`: [Validation.fieldErrors] maps `set1` to
  /// `set5` to the [SetErrorCode] name, [Validation.message] is the [MatchFormError] name.
  ///
  /// A valid form sends the sets won as the scores and the filled sets as `setScores`. A call while
  /// a submit is in flight returns that pending result. The result of the service is returned as is.
  ///
  /// With [correctionReason] (S69, the owner's correction of a FINISHED match) the same input goes to
  /// `MatchService.correctResult` with that reason instead of `submitResult`.
  Future<Result<Match>> submit({String? correctionReason}) async {
    final running = _inFlight;
    if (running != null) return running;

    _submitAttempted = true;
    final validation = _validation;
    if (!validation.isValid) {
      _notify();
      return Err<Match>(_validationError(validation));
    }

    final input = _resultInput(validation);
    final attempt = correctionReason == null
        ? _matches.submitResult(leagueId, match.id, input)
        : _matches.correctResult(
            leagueId,
            match.id,
            input,
            reason: correctionReason,
          );
    _inFlight = attempt;
    _notify();
    try {
      return await attempt;
    } finally {
      _inFlight = null;
      _notify();
    }
  }

  ResultInput _resultInput(MatchValidation validation) => ResultInput(
    homeScore: validation.homeWins,
    awayScore: validation.awayWins,
    setScores: SetScores(
      sets: [
        for (final set in _sets)
          if (set case SetDraft(home: final home?, away: final away?))
            SetScore(home: home, away: away),
      ],
    ),
  );

  Validation _validationError(MatchValidation validation) => Validation({
    for (final entry in validation.setErrors.entries)
      'set${entry.key + 1}': entry.value.name,
  }, validation.formError?.name);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The five rows from the stored set scores of [match]; rows past the stored sets are empty.
List<SetDraft> _preloadSets(Match match) {
  final stored = match.setScores?.sets ?? const <SetScore>[];
  return [
    for (var index = 0; index < setRowCount; index++)
      index < stored.length
          ? SetDraft(home: stored[index].home, away: stored[index].away)
          : const SetDraft(),
  ];
}

/// Parses typed text: digits only (other characters dropped), clamped to 99; empty is null.
int? _parseInput(String text) {
  final digits = text.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  // Leading zeros do not count; more than two significant digits is above the cap.
  final significant = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (significant.length > 2) return maxSetScore;
  final value = int.parse(significant);
  return value > maxSetScore ? maxSetScore : value;
}
