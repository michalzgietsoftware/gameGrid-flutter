import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/standings/compute_standings.dart';
import 'package:game_grid/domain/standings/standing_row.dart';
import 'package:game_grid/domain/tournament/group_ranking.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/models/team.dart';

Team team(String id) => Team(id: id, leagueId: 'l', name: id);

/// A FINISHED match [home]:[away] in sets; [sets] are optional set scores like `[(25, 20)]`.
Match m(String home, String away, int h, int a, {List<(int, int)>? sets}) =>
    Match(
      id: '$home-$away',
      scheduledAt: DateTime.utc(2026, 1, 1),
      status: MatchStatus.finished,
      homeTeam: MatchTeam(id: home, name: home),
      awayTeam: MatchTeam(id: away, name: away),
      homeScore: h,
      awayScore: a,
      setScores: sets == null
          ? null
          : SetScores(
              sets: [for (final (x, y) in sets) SetScore(home: x, away: y)],
            ),
    );

List<String> order(List<RankedRow> ranked) => [
  for (final r in ranked) r.row.teamId,
];

List<RankedRow> rank(
  List<String> ids,
  List<Match> matches, {
  Map<String, int> manual = const {},
}) => rankGroup(
  computeStandings([for (final id in ids) team(id)], matches),
  matches,
  manualRanks: manual,
);

void main() {
  test('equal points: more wins rank first', () {
    // a: W 3:2 (2 pts) + L 0:3 (0) = 2 pts, 1 win.
    // b: L 2:3 (1) + L 2:3 (1) = 2 pts, 0 wins.
    final matches = [m('a', 'b', 3, 2), m('c', 'a', 3, 0), m('d', 'b', 3, 2)];
    final ranked = rank(['a', 'b', 'c', 'd'], matches);
    expect(ranked.firstWhere((r) => r.row.teamId == 'a').row.points, 2);
    expect(ranked.firstWhere((r) => r.row.teamId == 'b').row.points, 1 + 1);
    expect(order(ranked), ['c', 'd', 'a', 'b']);
  });

  test('equal points and equal wins: set ratio decides', () {
    // a beats c 3:0, b beats d 3:1, c beats b 3:2, d beats a 3:2 -> ... simpler:
    // a: W 3:0 over x (3 pts, ratio inf); b: W 3:2 over y (2 pts) + ... make equal pts:
    // a: W 3:1 (3 pts, 3:1); b: W 3:0 -> 3 pts, 3:0 -> b first by ratio.
    final matches = [m('a', 'x', 3, 1), m('b', 'y', 3, 0)];
    final ranked = rank(['a', 'b', 'x', 'y'], matches);
    expect(order(ranked).take(2), ['b', 'a']);
    expect(ranked[0].equalToPrevious, isFalse);
  });

  test('small-point ratio decides when all matches have set scores', () {
    final matches = [
      m('a', 'x', 3, 0, sets: [(25, 20), (25, 20), (25, 20)]),
      m('b', 'y', 3, 0, sets: [(25, 10), (25, 10), (25, 10)]),
    ];
    final ranked = rank(['a', 'b', 'x', 'y'], matches);
    expect(order(ranked).take(2), ['b', 'a']);
  });

  test('small-point ratio is skipped when one team lacks set scores', () {
    final matches = [
      m('a', 'x', 3, 0, sets: [(25, 20), (25, 20), (25, 20)]),
      m('b', 'y', 3, 0), // no set scores
    ];
    final ranked = rank(['a', 'b', 'x', 'y'], matches);
    // a and b are equal: name order and the equal mark.
    expect(order(ranked).take(2), ['a', 'b']);
    expect(ranked[1].equalToPrevious, isTrue);
  });

  test('head-to-head decides between two teams equal on every total', () {
    // a: W b 3:0, L c 0:3, W d 3:0 -> 6 pts, 2 wins, sets 6:3. b: L a, W c, W d -> the same.
    // c and d both end on 3 pts, 1 win, sets 3:6; d beat c.
    final matches = [
      m('a', 'b', 3, 0),
      m('c', 'a', 3, 0),
      m('a', 'd', 3, 0),
      m('b', 'c', 3, 0),
      m('b', 'd', 3, 0),
      m('d', 'c', 3, 0),
    ];
    final ranked = rank(['a', 'b', 'c', 'd'], matches);
    expect(order(ranked), ['a', 'b', 'd', 'c']);
    expect(ranked.every((r) => !r.equalToPrevious), isTrue);
  });

  test('head-to-head mini table orders a non-circular three-way tie', () {
    // a, b, c are equal on points (6), wins (2) and set ratio (1.0). Mutual: c beat a and b,
    // a beat b -> mini table c, a, b. x and y are outside the tie.
    final matches = [
      m('a', 'b', 3, 2),
      m('a', 'c', 2, 3),
      m('a', 'x', 3, 0),
      m('a', 'y', 0, 3),
      m('b', 'c', 1, 3),
      m('b', 'x', 3, 2),
      m('b', 'y', 3, 1),
      m('c', 'x', 2, 3),
      m('c', 'y', 1, 3),
      m('x', 'y', 2, 3),
    ];
    final ranked = rank(['a', 'b', 'c', 'x', 'y'], matches);
    expect(order(ranked), ['y', 'c', 'a', 'b', 'x']);
    expect(ranked.every((r) => !r.equalToPrevious), isTrue);
  });

  test('a circular three-way tie stays tied and is marked equal', () {
    // a beats b, b beats c, c beats a, all 3:0, plus identical results against d.
    final matches = [
      m('a', 'b', 3, 0),
      m('b', 'c', 3, 0),
      m('c', 'a', 3, 0),
      m('a', 'd', 3, 0),
      m('b', 'd', 3, 0),
      m('c', 'd', 3, 0),
    ];
    final ranked = rank(['a', 'b', 'c', 'd'], matches);
    expect(order(ranked), ['a', 'b', 'c', 'd']);
    expect(ranked.map((r) => r.equalToPrevious), [false, true, true, false]);
  });

  test('manualRanks resolve a tie only when every tied team has a rank', () {
    final matches = [m('a', 'b', 3, 0), m('b', 'c', 3, 0), m('c', 'a', 3, 0)];
    final partial = rank(['a', 'b', 'c'], matches, manual: {'a': 2, 'b': 1});
    expect(partial.map((r) => r.equalToPrevious), [false, true, true]);
    final full = rank(
      ['a', 'b', 'c'],
      matches,
      manual: {'a': 3, 'b': 1, 'c': 2},
    );
    expect(order(full), ['b', 'c', 'a']);
    expect(full.every((r) => !r.equalToPrevious), isTrue);
  });

  test('ranks are positions and the inputs are not mutated', () {
    final matches = [m('a', 'b', 3, 0)];
    final rows = computeStandings([team('b'), team('a')], matches);
    final ranked = rankGroup(rows, matches);
    expect(ranked.map((r) => r.rank), [1, 2]);
    expect(rows.first.teamId, 'b');
  });

  test(
    'a sub-part of the mini table is resolved again among its own teams',
    () {
      // a, b, c, d are equal on every total (rows built by hand); e is above, f below.
      StandingRow row(String id, int points) => StandingRow(
        teamId: id,
        teamName: id,
        played: 3,
        wins: 1,
        losses: 2,
        points: points,
        setsWon: 3,
        setsLost: 6,
      );
      final rows = [
        row('a', 5),
        row('b', 5),
        row('c', 5),
        row('d', 5),
        row('e', 9),
        row('f', 0),
      ];
      // Mini table of a, b, c, d: a and b 6 pts each, c and d 3 pts each. Then each pair is
      // split by its own match: a beat b, d beat c.
      final ranked = rankGroup(rows, [
        m('a', 'b', 3, 0),
        m('a', 'd', 3, 0),
        m('c', 'a', 3, 0),
        m('b', 'c', 3, 0),
        m('b', 'd', 3, 0),
        m('d', 'c', 3, 0),
      ]);
      expect(order(ranked), ['e', 'a', 'b', 'd', 'c', 'f']);
      expect(ranked.every((r) => !r.equalToPrevious), isTrue);
    },
  );

  test('K30: tied teams are listed case-insensitively by name', () {
    final rows = computeStandings([
      Team(id: '1', leagueId: 'l', name: 'B'),
      Team(id: '2', leagueId: 'l', name: 'a'),
    ], const []);
    expect(order(rankGroup(rows, const [])), ['2', '1']);
  });

  test('K31 and KH: equal names fall back to the team id', () {
    final rows = computeStandings([
      Team(id: 'z', leagueId: 'l', name: 'X'),
      Team(id: 'y', leagueId: 'l', name: 'X'),
    ], const []);
    expect(order(rankGroup(rows, const [])), ['y', 'z']);
    final mixed = computeStandings([
      Team(id: 'z', leagueId: 'l', name: 'b'),
      Team(id: 'y', leagueId: 'l', name: 'A'),
      Team(id: 'x', leagueId: 'l', name: 'b'),
    ], const []);
    expect(order(rankGroup(mixed, const [])), ['y', 'x', 'z']);
  });

  test('K37: a 25:0 walkover-like win ranks above a 25:20 win', () {
    final matches = [
      m('a', 'x', 3, 0, sets: [(25, 0), (25, 0), (25, 0)]),
      m('b', 'y', 3, 0, sets: [(25, 20), (25, 20), (25, 20)]),
    ];
    expect(order(rank(['b', 'a', 'x', 'y'], matches)).take(2), ['a', 'b']);
  });
}
