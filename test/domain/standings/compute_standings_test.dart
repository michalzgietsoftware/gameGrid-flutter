import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/scoring/match_points.dart';
import 'package:game_grid/domain/standings/compute_standings.dart';
import 'package:game_grid/domain/standings/standing_row.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/models/team.dart';

Team team(String id, [String? name]) =>
    Team(id: id, leagueId: 'league-1', name: name ?? 'Team $id');

/// A FINISHED match with [home]:[away] sets, unless [status] or the scores say otherwise.
Match finished(
  String id,
  String homeId,
  String awayId, {
  int? home,
  int? away,
  MatchStatus status = MatchStatus.finished,
}) => Match(
  id: id,
  scheduledAt: DateTime.utc(2026, 1, 1, 18),
  status: status,
  homeTeam: MatchTeam(id: homeId, name: homeId),
  awayTeam: MatchTeam(id: awayId, name: awayId),
  homeScore: home,
  awayScore: away,
);

StandingRow rowOf(List<StandingRow> rows, String teamId) =>
    rows.firstWhere((row) => row.teamId == teamId);

void main() {
  group('computeStandings', () {
    test('the six legal final scores give the legacy points on both sides', () {
      // Cross-check against matchPoints (and so RULE-POINTS): one match per score, team "h" at
      // home, team "a" away. Each side's points must equal matchPoints for its own sets.
      const scores = [(3, 0), (3, 1), (3, 2), (2, 3), (1, 3), (0, 3)];
      for (final (home, away) in scores) {
        final rows = computeStandings(
          [team('h'), team('a')],
          [finished('m', 'h', 'a', home: home, away: away)],
        );
        expect(
          rowOf(rows, 'h').points,
          matchPoints(setsWon: home, setsLost: away),
          reason: 'home $home:$away',
        );
        expect(
          rowOf(rows, 'a').points,
          matchPoints(setsWon: away, setsLost: home),
          reason: 'away $away:$home',
        );
        expect(rowOf(rows, 'h').setsWon, home);
        expect(rowOf(rows, 'h').setsLost, away);
        expect(rowOf(rows, 'a').setsWon, away);
        expect(rowOf(rows, 'a').setsLost, home);
      }
    });

    test('RULE-POINTS table for both sides of each legal score', () {
      // Hand-checked against RULE-POINTS: 3:0 and 3:1 -> 3, 3:2 -> 2, 2:3 -> 1, 1:3 and 0:3 -> 0.
      // Each entry is (home sets, away sets, home points, away points).
      const vectors = [
        (3, 0, 3, 0),
        (3, 1, 3, 0),
        (3, 2, 2, 1),
        (2, 3, 1, 2),
        (1, 3, 0, 3),
        (0, 3, 0, 3),
      ];
      for (final (home, away, homePts, awayPts) in vectors) {
        final rows = computeStandings(
          [team('h'), team('a')],
          [finished('m', 'h', 'a', home: home, away: away)],
        );
        expect(rowOf(rows, 'h').points, homePts, reason: 'home $home:$away');
        expect(rowOf(rows, 'a').points, awayPts, reason: 'away $away:$home');
      }
    });

    test('a team with no matches still appears, with zeros (left join)', () {
      final rows = computeStandings(
        [team('a'), team('b'), team('lonely', 'Lonely')],
        [finished('m', 'a', 'b', home: 3, away: 0)],
      );
      expect(rows.map((row) => row.teamId), ['a', 'b', 'lonely']);
      expect(
        rowOf(rows, 'lonely'),
        const StandingRow(
          teamId: 'lonely',
          teamName: 'Lonely',
          played: 0,
          wins: 0,
          losses: 0,
          points: 0,
          setsWon: 0,
          setsLost: 0,
        ),
      );
    });

    test('a league with no teams gives no rows', () {
      expect(computeStandings(const [], const []), isEmpty);
    });

    test('only FINISHED matches with both scores count', () {
      final rows = computeStandings(
        [team('a'), team('b')],
        [
          finished('scheduled', 'a', 'b', status: MatchStatus.scheduled),
          finished('no-score', 'a', 'b', status: MatchStatus.finished),
          finished('half', 'a', 'b', home: 3, status: MatchStatus.finished),
          finished('done', 'a', 'b', home: 3, away: 1),
        ],
      );
      expect(rowOf(rows, 'a').played, 1);
      expect(rowOf(rows, 'a').points, 3);
      expect(rowOf(rows, 'b').played, 1);
      expect(rowOf(rows, 'b').losses, 1);
    });

    test('a scheduled match with stale scores is not counted', () {
      final rows = computeStandings(
        [team('a'), team('b')],
        [
          finished(
            'm',
            'a',
            'b',
            home: 3,
            away: 0,
            status: MatchStatus.scheduled,
          ),
        ],
      );
      expect(rowOf(rows, 'a').played, 0);
      expect(rowOf(rows, 'b').played, 0);
    });

    test('wins and losses count by sets; played is wins plus losses', () {
      final rows = computeStandings(
        [team('a'), team('b')],
        [
          finished('m1', 'a', 'b', home: 3, away: 2),
          finished('m2', 'b', 'a', home: 3, away: 0),
          finished('m3', 'a', 'b', home: 1, away: 3),
        ],
      );
      final a = rowOf(rows, 'a');
      expect(a.played, 3);
      expect(a.wins, 1);
      expect(a.losses, 2);
      expect(a.points, 2 + 0 + 0);
      expect(a.setsWon, 3 + 0 + 1);
      expect(a.setsLost, 2 + 3 + 3);
      final b = rowOf(rows, 'b');
      expect(b.wins, 2);
      expect(b.losses, 1);
      expect(b.points, 1 + 3 + 3);
    });

    test(
      'a side whose team id is not in teams gets no row, the other side counts',
      () {
        final rows = computeStandings(
          [team('a')],
          [finished('m', 'ghost', 'a', home: 3, away: 1)],
        );
        expect(rows, hasLength(1));
        final a = rowOf(rows, 'a');
        expect(a.played, 1);
        expect(a.wins, 0);
        expect(a.losses, 1);
        expect(a.points, 0);
        expect(a.setsWon, 1);
        expect(a.setsLost, 3);
      },
    );

    test('a repeated team id gives one row, the first entry wins', () {
      final rows = computeStandings([
        team('a', 'First'),
        team('a', 'Second'),
      ], const []);
      expect(rows, hasLength(1));
      expect(rows.single.teamName, 'First');
    });

    test('invalid counted scores are skipped and reported, never thrown', () {
      // Such rows can exist: the database score check runs only when set_scores is present.
      const invalid = [(3, 3), (0, 0), (4, 0), (-1, 3)];
      for (final (home, away) in invalid) {
        final skipped = <Match>[];
        final bad = finished('bad', 'a', 'b', home: home, away: away);
        final rows = computeStandings(
          [team('a'), team('b')],
          [bad],
          onInvalid: skipped.add,
        );
        expect(skipped, [bad], reason: 'skipped $home:$away');
        expect(rowOf(rows, 'a').played, 0, reason: '$home:$away');
        expect(rowOf(rows, 'b').played, 0, reason: '$home:$away');
        expect(rowOf(rows, 'a').points, 0, reason: '$home:$away');
      }
    });

    test('an invalid match is skipped while the other matches still count', () {
      final skipped = <Match>[];
      final rows = computeStandings(
        [team('a'), team('b'), team('c')],
        [
          finished('ok', 'a', 'b', home: 3, away: 1),
          finished('bad', 'a', 'c', home: 4, away: 0),
          finished('ok2', 'b', 'c', home: 2, away: 3),
        ],
        onInvalid: skipped.add,
      );
      expect(skipped.map((m) => m.id), ['bad']);
      // a: only "ok" counts (3:1 win, 3 points); the 4:0 is not counted at all.
      final a = rowOf(rows, 'a');
      expect(a.played, 1);
      expect(a.points, 3);
      expect(a.setsWon, 3);
      expect(a.setsLost, 1);
      // b: "ok" (1:3 loss, 0 points) and "ok2" (2:3 loss, 1 point).
      final b = rowOf(rows, 'b');
      expect(b.played, 2);
      expect(b.points, 1);
      expect(b.losses, 2);
      // c: "ok2" 3:2 win (2 points); the invalid 4:0 adds nothing.
      final c = rowOf(rows, 'c');
      expect(c.played, 1);
      expect(c.points, 2);
      expect(c.wins, 1);
    });

    test('without onInvalid an invalid match is still skipped, no throw', () {
      final rows = computeStandings(
        [team('a'), team('b')],
        [finished('bad', 'a', 'b', home: -1, away: 3)],
      );
      expect(rowOf(rows, 'a').played, 0);
      expect(rowOf(rows, 'b').played, 0);
    });

    test('4-team league: hand-computed table', () {
      // Six FINISHED matches, every pair once (home team first):
      //   m1: A 3:0 B   -> A 3 pts (won 3, lost 0), B 0 pts (won 0, lost 3)
      //   m2: C 3:2 D   -> C 2 pts (won 3, lost 2), D 1 pt  (won 2, lost 3)
      //   m3: A 2:3 C   -> A 1 pt  (won 2, lost 3), C 2 pts (won 3, lost 2)
      //   m4: B 3:1 D   -> B 3 pts (won 3, lost 1), D 0 pts (won 1, lost 3)
      //   m5: D 3:1 A   -> D 3 pts (won 3, lost 1), A 0 pts (won 1, lost 3)
      //   m6: B 2:3 C   -> B 1 pt  (won 2, lost 3), C 2 pts (won 3, lost 2)
      // Per team (played, wins, losses, points, sets won:lost):
      //   A: 3, 1, 2, 3+1+0 = 4, 3+2+1 = 6 : 0+3+3 = 6   ratio 6/6 = 1.0
      //   B: 3, 1, 2, 0+3+1 = 4, 0+3+2 = 5 : 3+1+3 = 7   ratio 5/7
      //   C: 3, 3, 0, 2+2+2 = 6, 3+3+3 = 9 : 2+2+2 = 6   ratio 9/6 = 1.5
      //   D: 3, 1, 2, 1+0+3 = 4, 2+1+3 = 6 : 3+3+1 = 7   ratio 6/7
      // Check: points sum 4+4+6+4 = 18 = 6 matches x 3 points each.
      //        sets won sum 6+5+9+6 = 26 = sets lost sum 6+7+6+7 = 26.
      final rows = computeStandings(
        [team('a', 'A'), team('b', 'B'), team('c', 'C'), team('d', 'D')],
        [
          finished('m1', 'a', 'b', home: 3, away: 0),
          finished('m2', 'c', 'd', home: 3, away: 2),
          finished('m3', 'a', 'c', home: 2, away: 3),
          finished('m4', 'b', 'd', home: 3, away: 1),
          finished('m5', 'd', 'a', home: 3, away: 1),
          finished('m6', 'b', 'c', home: 2, away: 3),
        ],
      );
      expect(rows, [
        const StandingRow(
          teamId: 'a',
          teamName: 'A',
          played: 3,
          wins: 1,
          losses: 2,
          points: 4,
          setsWon: 6,
          setsLost: 6,
          hasAllSetScores: false,
        ),
        const StandingRow(
          teamId: 'b',
          teamName: 'B',
          played: 3,
          wins: 1,
          losses: 2,
          points: 4,
          setsWon: 5,
          setsLost: 7,
          hasAllSetScores: false,
        ),
        const StandingRow(
          teamId: 'c',
          teamName: 'C',
          played: 3,
          wins: 3,
          losses: 0,
          points: 6,
          setsWon: 9,
          setsLost: 6,
          hasAllSetScores: false,
        ),
        const StandingRow(
          teamId: 'd',
          teamName: 'D',
          played: 3,
          wins: 1,
          losses: 2,
          points: 4,
          setsWon: 6,
          setsLost: 7,
          hasAllSetScores: false,
        ),
      ]);
    });

    test('rows follow the order of teams, and the inputs are not mutated', () {
      final teams = [team('b'), team('a')];
      final matches = [finished('m', 'a', 'b', home: 3, away: 2)];
      final teamsBefore = List<Team>.of(teams);
      final matchesBefore = List<Match>.of(matches);

      final rows = computeStandings(teams, matches);

      expect(rows.map((row) => row.teamId), ['b', 'a']);
      expect(teams, teamsBefore);
      expect(matches, matchesBefore);
    });

    test('small points are summed per side; one match without sets clears hasAllSetScores', () {
      final withSets = Match(
        id: 'm1',
        scheduledAt: DateTime.utc(2026, 1, 1, 18),
        status: MatchStatus.finished,
        homeTeam: const MatchTeam(id: 'a', name: 'a'),
        awayTeam: const MatchTeam(id: 'b', name: 'b'),
        homeScore: 3,
        awayScore: 1,
        setScores: const SetScores(
          sets: [
            SetScore(home: 25, away: 20),
            SetScore(home: 20, away: 25),
            SetScore(home: 25, away: 10),
            SetScore(home: 25, away: 15),
          ],
        ),
      );
      var rows = computeStandings([team('a'), team('b')], [withSets]);
      expect(rowOf(rows, 'a').smallPointsFor, 95);
      expect(rowOf(rows, 'a').smallPointsAgainst, 70);
      expect(rowOf(rows, 'b').smallPointsFor, 70);
      expect(rowOf(rows, 'a').hasAllSetScores, isTrue);
      expect(rowOf(rows, 'a').smallPointRatio, 95 / 70);

      rows = computeStandings(
        [team('a'), team('b'), team('c')],
        [withSets, finished('m2', 'a', 'c', home: 3, away: 0)],
      );
      expect(rowOf(rows, 'a').hasAllSetScores, isFalse);
      expect(rowOf(rows, 'b').hasAllSetScores, isTrue);
      expect(rowOf(rows, 'c').hasAllSetScores, isFalse);
      expect(rowOf(rows, 'a').smallPointsFor, 95);
    });

    test('K27: an empty set list does not count as set scores', () {
      final noSets = Match(
        id: 'm1',
        scheduledAt: DateTime.utc(2026, 1, 1, 18),
        status: MatchStatus.finished,
        homeTeam: const MatchTeam(id: 'a', name: 'a'),
        awayTeam: const MatchTeam(id: 'b', name: 'b'),
        homeScore: 3,
        awayScore: 0,
        setScores: const SetScores(sets: []),
      );
      final rows = computeStandings([team('a'), team('b')], [noSets]);
      expect(rowOf(rows, 'a').hasAllSetScores, isFalse);
      expect(rowOf(rows, 'b').hasAllSetScores, isFalse);
    });
  });

  group('computeStandings best of 3 (S158)', () {
    test('2:0, 2:1, 1:2 and 0:2 count with 3, 2, 1 and 0 points', () {
      const expected = [(2, 0, 3, 0), (2, 1, 2, 1), (1, 2, 1, 2), (0, 2, 0, 3)];
      for (final (home, away, homePoints, awayPoints) in expected) {
        final rows = computeStandings(
          [team('h'), team('a')],
          [finished('m', 'h', 'a', home: home, away: away)],
        );
        expect(rowOf(rows, 'h').points, homePoints, reason: '$home:$away');
        expect(rowOf(rows, 'a').points, awayPoints, reason: '$home:$away');
        expect(rowOf(rows, 'h').played, 1, reason: '$home:$away');
      }
    });

    test('2:2 and 2:3 style totals are still not a legal best of 3', () {
      final skipped = <Match>[];
      final bad = finished('bad', 'h', 'a', home: 2, away: 2);
      final rows = computeStandings(
        [team('h'), team('a')],
        [bad],
        onInvalid: skipped.add,
      );
      expect(skipped, [bad]);
      expect(rowOf(rows, 'h').played, 0);
    });
  });
}
