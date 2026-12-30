import 'set_draft.dart';
import 'set_rules.dart';

/// Form-level problem with a whole match, reported when every set itself is valid (legacy
/// DLG-ADD-RESULT form errors).
enum MatchFormError {
  /// Fewer than 3 sets are filled.
  tooFewSets,

  /// No team has won 3 sets yet.
  notFinished,

  /// The sets won do not add up to the sets played.
  countMismatch,
}

/// Result of [validateMatch]: per-set errors, one optional form error and the set tally.
final class MatchValidation {
  /// Creates a validation result. [setErrors] is copied into an unmodifiable map.
  MatchValidation({
    required Map<int, SetErrorCode> setErrors,
    required this.formError,
    required this.homeWins,
    required this.awayWins,
  }) : setErrors = Map.unmodifiable(setErrors);

  /// Error per set index (0 to 4). Only the first error found for a set is kept.
  final Map<int, SetErrorCode> setErrors;

  /// Form-level error. Null when there are set errors (they take precedence) or the match is
  /// valid.
  final MatchFormError? formError;

  /// Sets won by the home team.
  final int homeWins;

  /// Sets won by the away team.
  final int awayWins;

  /// True when there are no set errors and no form error.
  bool get isValid => setErrors.isEmpty && formError == null;
}

/// Validates a whole match, sets in order (index 0 is set 1, index 4 is the fifth set).
///
/// Follows the legacy `validateMatchScores` order: an empty set followed by a filled one is a
/// gap; a filled set after the match is decided is `afterFinished`; a half-filled set is
/// `bothRequired`; then the set rules of [validateSet]. The first error found for a set is kept.
/// Form errors are only computed when there are no set errors: fewer than 3 filled sets, then
/// no team at 3 sets, then a sets-won count that does not match the sets played.
///
/// Does not mutate [sets].
MatchValidation validateMatch(List<SetDraft> sets) {
  final setErrors = <int, SetErrorCode>{};
  void record(int index, SetErrorCode code) =>
      setErrors.putIfAbsent(index, () => code);

  var homeWins = 0;
  var awayWins = 0;
  var filledSets = 0;
  var matchFinished = false;
  var sawEmptySet = false;

  for (var index = 0; index < sets.length; index++) {
    final set = sets[index];
    final home = set.home;
    final away = set.away;

    if (home == null && away == null) {
      sawEmptySet = true;
      continue;
    }
    if (sawEmptySet) record(index, SetErrorCode.gap);
    filledSets++;

    if (matchFinished) {
      record(index, SetErrorCode.afterFinished);
      continue;
    }
    if (home == null || away == null) {
      record(index, SetErrorCode.bothRequired);
      continue;
    }

    final error = validateSet(home, away, isFifthSet: index == 4);
    if (error != null) record(index, error);

    // Only an error-free set counts toward the tally and the finish (S164): an invalid set, or
    // one after an empty set (gap), is not a won set.
    if (setErrors.containsKey(index)) continue;
    if (home > away) {
      homeWins++;
    } else if (away > home) {
      awayWins++;
    }
    if (homeWins == 3 || awayWins == 3) matchFinished = true;
  }

  MatchFormError? formError;
  if (setErrors.isEmpty) {
    if (filledSets < 3) {
      formError = MatchFormError.tooFewSets;
    } else if (!matchFinished) {
      formError = MatchFormError.notFinished;
    } else if (homeWins + awayWins != filledSets) {
      formError = MatchFormError.countMismatch;
    }
  }

  return MatchValidation(
    setErrors: setErrors,
    formError: formError,
    homeWins: homeWins,
    awayWins: awayWins,
  );
}
