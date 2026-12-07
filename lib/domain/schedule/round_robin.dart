import 'match_pair.dart';

/// Minimum number of teams for any round-robin (legacy validateTeamIds, minTeams = 2).
const int minRoundRobinTeams = 2;

/// Double round-robin pairings (legacy RULE-SCHEDULE): the first leg from the circle method,
/// then the same list with home and away swapped, in the same order. Total `n * (n - 1)`.
///
/// Throws [ArgumentError] for fewer than two ids or any empty id. The input is not mutated.
List<MatchPair> generateDoubleRoundRobin(List<String> teamIds) {
  final firstLeg = generateSingleRoundRobin(teamIds);
  final secondLeg = [
    for (final match in firstLeg)
      MatchPair(homeTeamId: match.awayTeamId, awayTeamId: match.homeTeamId),
  ];
  return [...firstLeg, ...secondLeg];
}

/// Single round-robin pairings from the circle method (legacy generateSingleRoundRobin).
/// Rounds are flattened in order; each unordered pair appears once. An odd team count gets a
/// bye, so there are `n - 1` rounds for `n` teams (including the bye).
///
/// Throws [ArgumentError] for fewer than two ids or any empty id. The input is not mutated.
List<MatchPair> generateSingleRoundRobin(List<String> teamIds) {
  _validateTeamIds(teamIds);

  // A null entry is the bye for odd team counts.
  final teams = <String?>[...teamIds];
  if (teams.length.isOdd) teams.add(null);

  final teamCount = teams.length;
  final roundCount = teamCount - 1;
  final pairsPerRound = teamCount ~/ 2;
  final matches = <MatchPair>[];

  for (var round = 0; round < roundCount; round++) {
    for (var i = 0; i < pairsPerRound; i++) {
      final first = teams[i];
      final last = teams[teamCount - 1 - i];
      if (first == null || last == null) continue; // bye
      // Even rounds (0-based) put the later-listed team at home, odd rounds the earlier one.
      matches.add(
        round.isEven
            ? MatchPair(homeTeamId: last, awayTeamId: first)
            : MatchPair(homeTeamId: first, awayTeamId: last),
      );
    }
    // Circle rotation: keep position 0 fixed, move the last entry to position 1.
    teams.insert(1, teams.removeLast());
  }
  return matches;
}

void _validateTeamIds(List<String> teamIds) {
  if (teamIds.length < minRoundRobinTeams) {
    throw ArgumentError(
      'This scheduling algorithm requires at least $minRoundRobinTeams teams, but got ${teamIds.length}',
    );
  }
  if (teamIds.any((id) => id.isEmpty)) {
    throw ArgumentError('All team IDs must be non-empty strings');
  }
}
