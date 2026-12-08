// Set-level volleyball rules (legacy RULE-SETS): 25 points to win a set, 15 in the fifth set,
// a 2-point lead, and exactly 2 points of margin once the winner is above the target.
//
// Same accept/reject decisions as the legacy `setScoresValidator.ts` and the database trigger
// `validate_set_scores`. Pure Dart, no I/O.

/// Points needed to win a regular set.
const int setTargetPoints = 25;

/// Points needed to win the fifth set.
const int fifthSetTargetPoints = 15;

/// Why a set or a match cannot be accepted. [validateSet] returns one of the first four codes;
/// [gap], [bothRequired] and [afterFinished] are set by `validateMatch` for a whole match.
enum SetErrorCode {
  /// The two scores are equal.
  equalScores,

  /// The winner has fewer points than the target.
  belowTarget,

  /// The winner leads by less than 2 points.
  leadTooSmall,

  /// The winner is above the target and does not lead by exactly 2.
  deuceMustBeTwo,

  /// A set is filled after an empty set.
  gap,

  /// Only one of the two scores of a started set is filled.
  bothRequired,

  /// A set is filled after one team has already won 3 sets.
  afterFinished,
}

/// Validates one set and returns the first rule it breaks, or null when the set is valid.
///
/// Checks run in legacy order: equal scores, then the winner's target, then the 2-point lead,
/// then the deuce rule. [isFifthSet] selects the 15-point target instead of 25.
SetErrorCode? validateSet(int home, int away, {required bool isFifthSet}) {
  final target = isFifthSet ? fifthSetTargetPoints : setTargetPoints;
  final winner = home > away ? home : away;
  final loser = home > away ? away : home;

  if (home == away) return SetErrorCode.equalScores;
  if (winner < target) return SetErrorCode.belowTarget;
  if (winner - loser < 2) return SetErrorCode.leadTooSmall;
  if (winner > target && winner - loser != 2) {
    return SetErrorCode.deuceMustBeTwo;
  }
  return null;
}
