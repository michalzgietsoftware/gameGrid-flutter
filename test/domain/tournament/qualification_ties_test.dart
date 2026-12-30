import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/standings/compute_standings.dart';
import 'package:game_grid/domain/tournament/group_ranking.dart';
import 'package:game_grid/domain/tournament/qualification.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';

Team team(String id) => Team(id: id, leagueId: 'l', name: id);

Match m(String home, String away, int h, int a) => Match(
  id: '$home-$away',
  scheduledAt: DateTime.utc(2026, 1, 1),
  status: MatchStatus.finished,
  homeTeam: MatchTeam(id: home, name: home),
  awayTeam: MatchTeam(id: away, name: away),
  homeScore: h,
  awayScore: a,
);

List<RankedRow> rankIds(
  List<String> ids,
  List<Match> matches, {
  Map<String, int> manual = const {},
}) => rankGroup(
  computeStandings([for (final id in ids) team(id)], matches),
  matches,
  manualRanks: manual,
);

/// Full round robin where the earlier id in [ids] always wins [win] : 0.
List<Match> strictOrder(List<String> ids, {int h = 3, int a = 0}) => [
  for (var i = 0; i < ids.length; i++)
    for (var j = i + 1; j < ids.length; j++) m(ids[i], ids[j], h, a),
];

/// Group of 4 whose places 2 to 4 are a circular tie: `${p}b`, `${p}c`, `${p}d` with 3 pts each.
List<RankedRow> circle(String p) {
  final ids = ['${p}a', '${p}b', '${p}c', '${p}d'];
  return rankIds(ids, [
    for (final low in ids.skip(1)) m(ids[0], low, 3, 0),
    m(ids[1], ids[2], 3, 0),
    m(ids[2], ids[3], 3, 0),
    m(ids[3], ids[1], 3, 0),
  ]);
}

List<RankedRow> strict(String p, int n) {
  final ids = [for (var i = 1; i <= n; i++) '$p$i'];
  return rankIds(ids, strictOrder(ids));
}

bool blocks(QualificationResult r, Set<String> ids) =>
    r.blockingTies.any((t) => t.containsAll(ids));

void main() {
  group('qualifiers boundary', () {
    QualificationResult run(List<String> aIds, List<Match> aMatches) {
      final bIds = ['b1', 'b2', 'b3', 'b4', 'b5'];
      final cIds = ['c1', 'c2', 'c3', 'c4'];
      final groups = {
        'A': rankIds(aIds, aMatches),
        'B': rankIds(bIds, strictOrder(bIds)),
        'C': rankIds(cIds, strictOrder(cIds)),
      };
      return qualifiers(groups, perGroup: 1, bestNext: 1);
    }

    final fiveIds = ['a1', 'a2', 'a3', 'a4', 'a5'];

    test(
      'a tie below the line that changes no trimmed total does not block',
      () {
        final result = run(fiveIds, [
          for (final top in ['a1', 'a2'])
            for (final low in fiveIds.skip(2)) m(top, low, 3, 0),
          m('a1', 'a2', 3, 0),
          m('a3', 'a4', 3, 0),
          m('a4', 'a5', 3, 0),
          m('a5', 'a3', 3, 0),
        ]);
        expect(
          result.blockingTies.any((t) => t.containsAll({'a3', 'a4', 'a5'})),
          isFalse,
        );
      },
    );

    test('a tie straddling the smallest size that decides a total blocks', () {
      final aMatches = [
        m('a1', 'a2', 3, 0),
        m('a1', 'a3', 3, 0),
        m('a1', 'a5', 3, 0),
        m('a2', 'a3', 3, 0),
        m('a2', 'a4', 3, 0),
        m('a3', 'a4', 3, 0),
        m('a3', 'a5', 3, 0),
      ];
      final result = run(fiveIds, aMatches);
      expect(
        result.blockingTies.any((t) => t.containsAll({'a4', 'a5'})),
        isTrue,
      );
      final bIds = ['b1', 'b2', 'b3', 'b4', 'b5'];
      final cIds = ['c1', 'c2', 'c3', 'c4'];
      final manual = qualifiers(
        {
          'A': rankIds(fiveIds, aMatches, manual: {'a4': 1, 'a5': 2}),
          'B': rankIds(bIds, strictOrder(bIds)),
          'C': rankIds(cIds, strictOrder(cIds)),
        },
        perGroup: 1,
        bestNext: 1,
      );
      expect(
        manual.blockingTies.any((t) => t.containsAll({'a4', 'a5'})),
        isFalse,
      );
    });

    test('K42: a straddling tie still blocks when a1 also beat a4', () {
      final result = run(fiveIds, [
        m('a1', 'a2', 3, 0),
        m('a1', 'a3', 3, 0),
        m('a1', 'a4', 3, 0),
        m('a1', 'a5', 3, 0),
        m('a2', 'a3', 3, 0),
        m('a2', 'a4', 3, 0),
        m('a3', 'a4', 3, 0),
        m('a3', 'a5', 3, 0),
      ]);
      expect(
        result.blockingTies.any((t) => t.containsAll({'a4', 'a5'})),
        isTrue,
      );
    });
  });

  group('qualifiers fix run', () {
    test('a tie at rank perGroup + 1 that cannot reach the pool does not block', () {
      // y2 has 6 pts against 3 for xb, xc, xd: one best-next place goes to y2.
      final result = qualifiers(
        {'X': circle('x'), 'Y': strict('y', 4)},
        perGroup: 1,
        bestNext: 1,
      );
      expect(result.seeds.last.teamId, 'y2');
      expect(result.blockingTies.any((t) => t.contains('xb')), isFalse);
    });

    test('a tie at rank perGroup + 1 that can reach the pool blocks', () {
      // Both groups have a circular tie at places 2 to 4: the pool is tied as well.
      final result = qualifiers(
        {'X': circle('x'), 'Y': circle('y')},
        perGroup: 1,
        bestNext: 1,
      );
      expect(
        result.blockingTies.any((t) => t.containsAll({'xb', 'xc', 'xd'})),
        isTrue,
      );
    });

    test(
      'a tie between two eliminated best-next candidates does not block',
      () {
        // Three groups of 3: a2 is the clear best second; b2 and c2 tie and are both out.
        List<RankedRow> weak(String p) {
          final ids = ['${p}1', '${p}2', '${p}3'];
          return rankIds(ids, [
            m(ids[0], ids[1], 3, 0),
            m(ids[0], ids[2], 3, 0),
            m(ids[1], ids[2], 3, 2),
          ]);
        }

        final result = qualifiers(
          {'A': strict('a', 3), 'B': weak('b'), 'C': weak('c')},
          perGroup: 1,
          bestNext: 1,
        );
        expect(result.seeds.last.teamId, 'a2');
        expect(result.blockingTies.any((t) => t.contains('b2')), isFalse);
      },
    );

    test(
      'a tie below the smallest size changing no trimmed total does not block',
      () {
        final ids = ['a1', 'a2', 'a3', 'a4', 'a5'];
        final bIds = ['b1', 'b2', 'b3', 'b4'];
        final aMatches = [
          for (final low in ['a2', 'a3', 'a4', 'a5']) m('a1', low, 3, 0),
          m('a2', 'a4', 3, 0),
          m('a2', 'a3', 3, 0),
          m('a3', 'a4', 3, 0),
          m('a3', 'a5', 3, 0),
        ];
        final result = qualifiers(
          {'A': rankIds(ids, aMatches), 'B': rankIds(bIds, strictOrder(bIds))},
          perGroup: 1,
          bestNext: 0,
        );
        expect(result.blockingTies.any((t) => t.contains('a4')), isFalse);
      },
    );

    test('same-rank seeds use the trimmed totals of the bigger group', () {
      // Groups 4 and 3 in strict order, q = 2: a1 (4 team group) loses the match against a4,
      // so a1 and d1 tie with 6 pts each.
      final result = qualifiers(
        {'A': strict('a', 4), 'D': strict('d', 3)},
        perGroup: 2,
        bestNext: 0,
      );
      expect(
        result.blockingTies.any((t) => t.containsAll({'a1', 'd1'})),
        isTrue,
      );
    });

    test('in-group manual ranks never settle a cross-group tie', () {
      // Groups A and B of 4 with a circular tie at places 2 to 4 each.
      final manual = {'a3': 1, 'a2': 2, 'a4': 3, 'b4': 4, 'b2': 5, 'b3': 6};
      List<RankedRow> grp(String p) {
        final ids = ['${p}1', '${p}2', '${p}3', '${p}4'];
        return rankIds(ids, [
          for (final low in ids.skip(1)) m(ids[0], low, 3, 0),
          m(ids[1], ids[2], 3, 0),
          m(ids[2], ids[3], 3, 0),
          m(ids[3], ids[1], 3, 0),
        ], manual: manual);
      }

      final groups = {'A': grp('a'), 'B': grp('b')};
      final result = qualifiers(groups, perGroup: 2, bestNext: 0);
      expect(
        result.blockingTies.any((t) => t.containsAll({'a3', 'b4'})),
        isTrue,
      );
      final cleared = qualifiers(
        groups,
        perGroup: 2,
        bestNext: 0,
        crossRanks: {'a1': 1, 'b1': 2, 'a3': 1, 'b4': 2},
      );
      expect(cleared.blockingTies, isEmpty);
    });

    test(
      'K15: a tie at rank perGroup + 1 better than the runner-up blocks',
      () {
        final ids = ['y1', 'y2', 'y3', 'y4'];
        final y = rankIds(ids, [
          for (final low in ids.skip(1)) m('y1', low, 3, 0),
        ]);
        final result = qualifiers(
          {'X': circle('x'), 'Y': y},
          perGroup: 1,
          bestNext: 1,
        );
        expect(
          result.blockingTies.any((t) => t.containsAll({'xb', 'xc', 'xd'})),
          isTrue,
        );
      },
    );

    test(
      'a tie straddling the smallest size in a bigger group uses trimmed rows',
      () {
        // A has 4 teams, a3 and a4 never met and are equal; D has 3 teams, so the trimmed a3
        // or a4 (0 pts) ties d3 for the one best-next place.
        final aMatches = [
          m('a1', 'a2', 3, 0),
          m('a1', 'a3', 3, 0),
          m('a1', 'a4', 3, 0),
          m('a2', 'a3', 3, 0),
          m('a2', 'a4', 3, 0),
        ];
        final result = qualifiers(
          {
            'A': rankIds(['a1', 'a2', 'a3', 'a4'], aMatches),
            'D': strict('d', 3),
          },
          perGroup: 2,
          bestNext: 1,
        );
        expect(
          result.blockingTies.any((t) => t.containsAll({'a3', 'a4'})),
          isTrue,
        );
      },
    );

    test('crossRanks decide whether an in-group tie contends', () {
      final order = {'yb': 1, 'yc': 2, 'yd': 3, 'xb': 4, 'xc': 5, 'xd': 6};
      final groups = {'X': circle('x'), 'Y': circle('y')};
      final result = qualifiers(
        groups,
        perGroup: 1,
        bestNext: 1,
        crossRanks: order,
      );
      expect(
        result.blockingTies.any((t) => t.containsAll({'xb', 'xc', 'xd'})),
        isFalse,
      );
      expect(
        result.blockingTies.any((t) => t.containsAll({'yb', 'yc', 'yd'})),
        isTrue,
      );
    });

    test('playoff: a three-way tie at places 2 to 4 blocks for two places', () {
      final table = circle('x');
      expect(playoffQualifiers(table, 2).blockingTies, [
        {'xb', 'xc', 'xd'},
      ]);
    });
  });

  group('qualifiers fix run 2', () {
    // Mutants with no killing input found (treated as equivalent): checking only the first kept
    // member of each choice in `_tieContends` (every member is a candidate in another choice for
    // the 2- and 3-team ties tried), and not reordering the group in `_trimChangesOutcome` (a
    // straddling tie changes the rank `perGroup + 1` entry only when `_tieContends` already
    // decides it).
    test('P3: a straddling tie that changes no seed does not block', () {
      // A of 5, B of 4, q = 1, k = 0: a4 and a5 tie at places 4 and 5 and never met. The
      // trimmed a1 has 9 pts whichever of them is kept; b1 has 6 (every match 3:2).
      final aIds = ['a1', 'a2', 'a3', 'a4', 'a5'];
      final aMatches = [
        m('a1', 'a2', 3, 0),
        m('a1', 'a3', 3, 0),
        m('a1', 'a4', 3, 0),
        m('a1', 'a5', 3, 1),
        m('a2', 'a3', 3, 0),
        m('a2', 'a5', 3, 0),
        m('a2', 'a4', 3, 1),
        m('a3', 'a4', 3, 0),
        m('a3', 'a5', 3, 0),
      ];
      final bIds = ['b1', 'b2', 'b3', 'b4'];
      final b = rankIds(bIds, strictOrder(bIds, h: 3, a: 2));
      QualificationResult run(Map<String, int> manual) => qualifiers(
        {'A': rankIds(aIds, aMatches, manual: manual), 'B': b},
        perGroup: 1,
        bestNext: 0,
      );
      final open = run(const {});
      expect(open.seeds.map((s) => s.teamId), ['a1', 'b1']);
      expect(open.blockingTies, isEmpty);
      expect(run({'a4': 1, 'a5': 2}).seeds, open.seeds);
      expect(run({'a4': 2, 'a5': 1}).seeds, open.seeds);
    });

    test('KA: candidate rows of a bigger group are trimmed', () {
      // x2 and x3 tie at place 2; untrimmed they beat y2 on set ratio, trimmed they have
      // 3 pts against 6.
      final xIds = ['x1', 'x2', 'x3', 'x4', 'x5'];
      final x = rankIds(xIds, [
        for (final low in ['x2', 'x3', 'x4', 'x5']) m('x1', low, 3, 0),
        m('x2', 'x4', 3, 0),
        m('x2', 'x5', 3, 0),
        m('x3', 'x4', 3, 0),
        m('x3', 'x5', 3, 0),
        m('x4', 'x5', 3, 0),
      ]);
      final yIds = ['y1', 'y2', 'y3', 'y4'];
      final y = rankIds(yIds, [
        for (final low in ['y2', 'y3', 'y4']) m('y1', low, 3, 0),
        m('y2', 'y3', 3, 1),
        m('y2', 'y4', 3, 1),
        m('y3', 'y4', 3, 0),
      ]);
      final r = qualifiers({'X': x, 'Y': y}, perGroup: 1, bestNext: 1);
      expect(blocks(r, {'x2', 'x3'}), isFalse);
    });

    test('KB: other groups are compared on trimmed rows', () {
      // The untrimmed y2 has 5 pts, the trimmed y2 2 pts against 3 for xb, xc, xd.
      final yIds = ['y1', 'y2', 'y3', 'y4', 'y5'];
      final y = rankIds(yIds, [
        for (final low in ['y2', 'y3', 'y4', 'y5']) m('y1', low, 3, 0),
        m('y2', 'y4', 3, 2),
        m('y2', 'y5', 3, 0),
      ]);
      expect(y.map((r) => r.row.teamId).take(2), ['y1', 'y2']);
      final r = qualifiers(
        {'X': circle('x'), 'Y': y},
        perGroup: 1,
        bestNext: 1,
      );
      expect(blocks(r, {'xb', 'xc', 'xd'}), isTrue);
    });

    for (final strongFirst in [true, false]) {
      test(
        'KC: one of two tied candidates contends (strong first: $strongFirst)',
        () {
          // x2 and x3 tie at places 3 and 4; the strong one beat x4, the weak one lost to it.
          final s = strongFirst ? 'x2' : 'x3';
          final w = strongFirst ? 'x3' : 'x2';
          final xIds = ['x1', 'x2', 'x3', 'x4', 'x5'];
          final x = rankIds(xIds, [
            for (final low in ['x2', 'x3', 'x4', 'x5']) m('x1', low, 3, 0),
            m(s, 'x4', 3, 0),
            m('x5', s, 3, 0),
            m('x4', w, 3, 0),
            m(w, 'x5', 3, 0),
            m('x4', 'x5', 3, 0),
          ]);
          expect(x.map((r) => r.row.teamId).take(2), ['x1', 'x4']);
          final yIds = ['y1', 'y2', 'y3', 'y4'];
          final y = rankIds(yIds, [
            ...strictOrder(['y1', 'y2', 'y3']),
            m('y1', 'y4', 3, 0),
            m('y2', 'y4', 3, 0),
            m('y3', 'y4', 3, 2),
          ]);
          final r = qualifiers({'X': x, 'Y': y}, perGroup: 2, bestNext: 1);
          expect(blocks(r, {'x2', 'x3'}), isTrue);
        },
      );
    }

    test('KE: a straddling tie that changes the team just above it blocks', () {
      // a3 beat a4 and never met a5: which of a4, a5 is kept decides a3's trimmed row.
      final aIds = ['a1', 'a2', 'a3', 'a4', 'a5'];
      final a = rankIds(aIds, [
        m('a1', 'a2', 3, 0),
        m('a1', 'a3', 3, 0),
        m('a1', 'a4', 3, 0),
        m('a1', 'a5', 3, 0),
        m('a2', 'a3', 3, 0),
        m('a2', 'a4', 3, 0),
        m('a2', 'a5', 3, 0),
        m('a3', 'a4', 3, 0),
      ]);
      final r = qualifiers(
        {'A': a, 'B': strict('b', 4), 'C': strict('c', 4)},
        perGroup: 2,
        bestNext: 1,
      );
      expect(blocks(r, {'a4', 'a5'}), isTrue);
    });

    // A of 5 and B of 4, q = 1, k = 0. a4 and a5 tie at places 4 and 5 and never met; a1's
    // trimmed row depends on which of them is kept.
    QualificationResult straddle(String a1VsA5, List<Match> rest) {
      final aIds = ['a1', 'a2', 'a3', 'a4', 'a5'];
      final (h, a) = (int.parse(a1VsA5[0]), int.parse(a1VsA5[2]));
      final aMatches = [
        m('a1', 'a2', 3, 0),
        m('a1', 'a3', 3, 0),
        m('a1', 'a4', 3, 0),
        m('a1', 'a5', h, a),
        m('a2', 'a3', 3, 0),
        m('a3', 'a4', 3, 0),
        m('a3', 'a5', 3, 0),
        ...rest,
      ];
      final ranked = rankIds(aIds, aMatches);
      expect(ranked[4].equalToPrevious, isTrue);
      final bIds = ['b1', 'b2', 'b3', 'b4'];
      final b = rankIds(bIds, [
        m('b1', 'b2', 3, 1),
        m('b1', 'b3', 3, 0),
        m('b1', 'b4', 3, 0),
        ...strictOrder(['b2', 'b3', 'b4']),
      ]);
      return qualifiers({'A': ranked, 'B': b}, perGroup: 1, bestNext: 0);
    }

    test(
      'a straddling tie blocks when it decides whether a seed tie opens',
      () {
        // Kept a4: a1 9 pts 9:0, above b1 (9:1). Kept a5: a1 9:1, tied with b1. The seeds
        // are a1, b1 both ways; only the open cross-group tie differs.
        final r = straddle('3:1', [m('a2', 'a4', 3, 1), m('a2', 'a5', 3, 0)]);
        expect(r.seeds.map((s) => s.teamId), ['a1', 'b1']);
        expect(r.blockingTies, [
          {'a4', 'a5'},
        ]);
      },
    );

    test('a straddling tie blocks when it flips the seed order', () {
      // Kept a4: a1 9 pts, above b1. Kept a5: a1 8 pts (3:2), below b1. No tie either way.
      final r = straddle('3:2', [m('a2', 'a4', 3, 2), m('a2', 'a5', 3, 0)]);
      expect(r.blockingTies, [
        {'a4', 'a5'},
      ]);
    });
  });
}
