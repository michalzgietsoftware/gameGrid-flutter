import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/standings/compute_standings.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/models/team.dart';

/// A walkover (S160) is a normal result with complete scores: 3:0 with three 25:0 sets, so the winner has
/// 3 points and the other team 0, and no special case is needed.
void main() {
  Team team(String id) => Team(id: id, leagueId: 'league-1', name: 'Team $id');

  Match walkover({required bool homeWins}) => Match(
    id: 'm-1',
    scheduledAt: DateTime.utc(2026, 12, 7, 10),
    status: MatchStatus.finished,
    homeTeam: const MatchTeam(id: 'h', name: 'h'),
    awayTeam: const MatchTeam(id: 'a', name: 'a'),
    homeScore: homeWins ? 3 : 0,
    awayScore: homeWins ? 0 : 3,
    setScores: SetScores(
      sets: [
        for (var i = 0; i < 3; i++)
          SetScore(home: homeWins ? 25 : 0, away: homeWins ? 0 : 25),
      ],
    ),
    walkover: true,
  );

  for (final homeWins in [true, false]) {
    test(
      'walkover for the ${homeWins ? 'home' : 'away'} team: 3 and 0 points, sets 3:0',
      () {
        final rows = computeStandings(
          [team('h'), team('a')],
          [walkover(homeWins: homeWins)],
        );

        final winner = rows.firstWhere(
          (r) => r.teamId == (homeWins ? 'h' : 'a'),
        );
        final loser = rows.firstWhere(
          (r) => r.teamId == (homeWins ? 'a' : 'h'),
        );
        expect(winner.points, 3);
        expect(winner.wins, 1);
        expect(winner.setsWon, 3);
        expect(winner.setsLost, 0);
        expect(loser.points, 0);
        expect(loser.losses, 1);
        expect(loser.setsWon, 0);
        expect(loser.setsLost, 3);
      },
    );
  }
}
