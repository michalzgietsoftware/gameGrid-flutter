/// One team's line in the standings table (S38, legacy RULE-POINTS and RULE-SORT).
///
/// Built by `computeStandings` from the teams and the finished matches of a league. Immutable,
/// with value equality. The rank is not stored here: it is the 1-based position after
/// `sortStandings`, computed by the caller.
class StandingRow {
  const StandingRow({
    required this.teamId,
    required this.teamName,
    required this.played,
    required this.wins,
    required this.losses,
    required this.points,
    required this.setsWon,
    required this.setsLost,
    this.smallPointsFor = 0,
    this.smallPointsAgainst = 0,
    this.hasAllSetScores = true,
  });

  /// Id of the team (`teams.id`).
  final String teamId;

  /// Team name as stored; sorting compares it case-insensitively.
  final String teamName;

  /// Number of counted matches (FINISHED with both scores set).
  final int played;

  /// Counted matches the team won by sets.
  final int wins;

  /// Counted matches the team lost by sets.
  final int losses;

  /// Sum of `matchPoints` over the counted matches.
  final int points;

  /// Sets won over all counted matches.
  final int setsWon;

  /// Sets lost over all counted matches.
  final int setsLost;

  /// Small points (rally points) scored over the counted matches that have set scores (S147).
  final int smallPointsFor;

  /// Small points conceded over the counted matches that have set scores (S147).
  final int smallPointsAgainst;

  /// True when every counted match of the team has set scores (S147); vacuously true without
  /// counted matches. The small-point ratio is a tie-break key only when this holds for all
  /// compared teams.
  final bool hasAllSetScores;

  /// Small-point ratio `smallPointsFor / smallPointsAgainst` (S147), with the same edge cases as
  /// [setRatio].
  double get smallPointRatio {
    if (smallPointsAgainst == 0) {
      return smallPointsFor > 0 ? double.infinity : 0;
    }
    return smallPointsFor / smallPointsAgainst;
  }

  /// Set ratio `setsWon / setsLost` used as the second sort key.
  ///
  /// `double.infinity` when no set was lost and at least one was won (legacy `Infinity`); `0`
  /// when no set was won and none lost; otherwise the plain quotient.
  double get setRatio {
    if (setsLost == 0) {
      return setsWon > 0 ? double.infinity : 0;
    }
    return setsWon / setsLost;
  }

  @override
  bool operator ==(Object other) =>
      other is StandingRow &&
      other.teamId == teamId &&
      other.teamName == teamName &&
      other.played == played &&
      other.wins == wins &&
      other.losses == losses &&
      other.points == points &&
      other.setsWon == setsWon &&
      other.setsLost == setsLost &&
      other.smallPointsFor == smallPointsFor &&
      other.smallPointsAgainst == smallPointsAgainst &&
      other.hasAllSetScores == hasAllSetScores;

  @override
  int get hashCode => Object.hash(
    teamId,
    teamName,
    played,
    wins,
    losses,
    points,
    setsWon,
    setsLost,
    smallPointsFor,
    smallPointsAgainst,
    hasAllSetScores,
  );

  @override
  String toString() =>
      'StandingRow($teamName, pts $points, $setsWon:$setsLost sets, '
      'played $played, $wins W $losses L)';
}
