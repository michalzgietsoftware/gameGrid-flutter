import '../../models/match.dart';
import '../../models/set_scores.dart';
import '../../models/team.dart';
import '../scoring/match_points.dart';
import 'standing_row.dart';

/// Computes the standings table of a league from its teams and matches (S38).
///
/// This replaces the SQL view `league_standings` (legacy RULE-POINTS, API-STANDINGS) on the
/// client. Only matches with status FINISHED and both scores set are counted; other matches are
/// skipped without error. For a counted match the home team's sets are `homeScore` and the away
/// team's are `awayScore`; a win is more sets than the opponent, a loss is fewer, and points come
/// from [standingsPoints] (3, 2, 1 or 0). Best of 3 results (2:0, 2:1, 1:2, 0:2, S158) count like the SQL view; a 2:2 or a 2:3 total is still best of 5.
///
/// Every team in [teams] gets a row, also a team with no counted match (the view uses a left
/// join). A side of a match whose team id is not in [teams] gets no row; the other side still
/// gets its row and the match counts for it. If [teams] repeats an id, the first entry wins.
///
/// Rows are returned in the order of [teams], not sorted; pass them to `sortStandings` for the
/// table order. The inputs are not mutated. [onInvalid] is an optional named callback, so the
/// two-argument call of the spec API still works.
///
/// The small points (S147) are summed over the counted matches that have set scores;
/// `hasAllSetScores` is false as soon as one counted match of the team has none.
///
/// A counted match whose score is not a legal final result (for example 3:3, 0:0, 4:0 or -1:3) is
/// skipped: it adds nothing to any row. Such rows can exist in the database, because the score
/// check only runs when the set scores are present. Each skipped match is passed to [onInvalid]
/// when given; the function never throws for them.
///
List<StandingRow> computeStandings(
  List<Team> teams,
  List<Match> matches, {
  void Function(Match skipped)? onInvalid,
}) {
  // Insertion-ordered: a Map literal is a LinkedHashMap, so rows keep the order of [teams].
  final tallies = <String, _Tally>{};
  for (final team in teams) {
    tallies.putIfAbsent(team.id, () => _Tally(team.id, team.name));
  }

  for (final match in matches) {
    if (match.status != MatchStatus.finished) continue;
    final homeScore = match.homeScore;
    final awayScore = match.awayScore;
    if (homeScore == null || awayScore == null) continue;
    if (!isCountedFinalScore(homeScore, awayScore)) {
      onInvalid?.call(match);
      continue;
    }

    final homePoints = standingsPoints(setsWon: homeScore, setsLost: awayScore);
    final awayPoints = standingsPoints(setsWon: awayScore, setsLost: homeScore);

    final home = tallies[match.homeTeam.id];
    final away = tallies[match.awayTeam.id];
    final sets = match.setScores?.sets;
    var homeSmall = 0;
    var awaySmall = 0;
    for (final set in sets ?? const <SetScore>[]) {
      homeSmall += set.home;
      awaySmall += set.away;
    }
    final hasSets = sets != null && sets.isNotEmpty;
    home?.record(
      setsWon: homeScore,
      setsLost: awayScore,
      points: homePoints,
      smallFor: homeSmall,
      smallAgainst: awaySmall,
      hasSets: hasSets,
    );
    away?.record(
      setsWon: awayScore,
      setsLost: homeScore,
      points: awayPoints,
      smallFor: awaySmall,
      smallAgainst: homeSmall,
      hasSets: hasSets,
    );
  }

  return [for (final tally in tallies.values) tally.toRow()];
}

/// Mutable running totals of one team while the matches are walked. Private to this file.
class _Tally {
  _Tally(this.teamId, this.teamName);

  final String teamId;
  final String teamName;
  int played = 0;
  int wins = 0;
  int losses = 0;
  int points = 0;
  int setsWon = 0;
  int setsLost = 0;
  int smallFor = 0;
  int smallAgainst = 0;
  bool allSetScores = true;

  /// Adds one counted match from this team's point of view.
  void record({
    required int setsWon,
    required int setsLost,
    required int points,
    required int smallFor,
    required int smallAgainst,
    required bool hasSets,
  }) {
    played++;
    if (setsWon > setsLost) {
      wins++;
    } else {
      losses++;
    }
    this.points += points;
    this.setsWon += setsWon;
    this.setsLost += setsLost;
    this.smallFor += smallFor;
    this.smallAgainst += smallAgainst;
    if (!hasSets) allSetScores = false;
  }

  StandingRow toRow() => StandingRow(
    teamId: teamId,
    teamName: teamName,
    played: played,
    wins: wins,
    losses: losses,
    points: points,
    setsWon: setsWon,
    setsLost: setsLost,
    smallPointsFor: smallFor,
    smallPointsAgainst: smallAgainst,
    hasAllSetScores: allSetScores,
  );
}
