// Match-level scoring rules: the final score table and the standings points (legacy
// RULE-SCORE and RULE-POINTS, `calculateMatchPoints`). Pure Dart, no I/O.

/// True when [home]:[away] is a legal final match score: the winner has 3 sets and the loser
/// 0, 1 or 2 (3:0, 3:1, 3:2, 2:3, 1:3, 0:3).
bool isValidFinalScore(int home, int away) =>
    (home == 3 && away >= 0 && away <= 2) ||
    (away == 3 && home >= 0 && home <= 2);

/// Standings points for a team in one finished match: 3 for a win 3:0 or 3:1, 2 for 3:2, 1 for
/// a 2:3 loss, 0 for 0:3 and 1:3.
///
/// Throws [ArgumentError] for a negative count, for a result where neither team has 3 sets, and
/// for a total that is not 3, 4 or 5 sets. The messages are the legacy ones.
int matchPoints({required int setsWon, required int setsLost}) {
  if (setsWon < 0 || setsLost < 0) {
    throw ArgumentError(
      'Invalid volleyball match result: $setsWon:$setsLost. Sets cannot be negative.',
    );
  }
  if (setsWon != 3 && setsLost != 3) {
    throw ArgumentError(
      'Invalid volleyball match result: $setsWon:$setsLost. One team must win 3 sets.',
    );
  }
  final totalSets = setsWon + setsLost;
  if (totalSets < 3 || totalSets > 5) {
    throw ArgumentError(
      'Invalid volleyball match result: $setsWon:$setsLost. Total sets must be 3, 4, or 5.',
    );
  }

  if (setsWon == 3) return setsLost <= 1 ? 3 : 2;
  // Here setsLost is 3 and setsWon is 0, 1 or 2.
  return setsWon == 2 ? 1 : 0;
}

/// True when [home]:[away] is a legal final score for the standings: a best of 5 result (see
/// [isValidFinalScore]) or a best of 3 result (S158: the winner has 2 sets and the loser 0 or
/// 1). The SQL `league_standings` and the S157 playoff ranking count both.
bool isCountedFinalScore(int home, int away) =>
    isValidFinalScore(home, away) ||
    (home == 2 && away >= 0 && away <= 1) ||
    (away == 2 && home >= 0 && home <= 1);

/// Standings points for one side of a result that [isCountedFinalScore] accepts. Best of 5 is
/// [matchPoints]; best of 3 gives 3 for 2:0, 2 for 2:1, 1 for 1:2 and 0 for 0:2 (S158).
int standingsPoints({required int setsWon, required int setsLost}) {
  if (setsWon == 2 && setsLost <= 1) return setsLost == 0 ? 3 : 2;
  if (setsLost == 2 && setsWon <= 1) return setsWon == 1 ? 1 : 0;
  return matchPoints(setsWon: setsWon, setsLost: setsLost);
}
