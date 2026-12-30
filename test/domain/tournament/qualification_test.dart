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

void main() {
  group('qualificationOptions', () {
    test('groups 4, 4, 4, 3', () {
      final options = qualificationOptions([4, 4, 4, 3]);
      const full = QualificationOption(
        perGroup: 2,
        bestNext: 0,
        qualified: 8,
        bracketSize: 8,
        byes: 0,
      );
      const semi = QualificationOption(
        perGroup: 1,
        bestNext: 0,
        qualified: 4,
        bracketSize: 4,
        byes: 0,
      );
      expect(options, contains(full));
      expect(options, contains(semi));
      expect(full.noBye, isTrue);
      expect(semi.noBye, isTrue);
      expect(options.every((o) => o.perGroup <= 2), isTrue);
    });

    test('groups 5, 5, 5', () {
      final options = qualificationOptions([5, 5, 5]);
      const withByes = QualificationOption(
        perGroup: 2,
        bestNext: 0,
        qualified: 6,
        bracketSize: 8,
        byes: 2,
      );
      expect(options, contains(withByes));
      expect(withByes.noBye, isFalse);
      expect(
        options,
        contains(
          const QualificationOption(
            perGroup: 2,
            bestNext: 2,
            qualified: 8,
            bracketSize: 8,
            byes: 0,
          ),
        ),
      );
    });

    test('S145 section 4 table rows and the empty case', () {
      expect(
        qualificationOptions([5, 5, 5, 5, 5]),
        containsAll([
          const QualificationOption(
            perGroup: 1,
            bestNext: 3,
            qualified: 8,
            bracketSize: 8,
            byes: 0,
          ),
          const QualificationOption(
            perGroup: 2,
            bestNext: 0,
            qualified: 10,
            bracketSize: 16,
            byes: 6,
          ),
        ]),
      );
      expect(qualificationOptions(const []), isEmpty);
    });

    test('K34 and K35: k stays below the group count and Q is at least 2', () {
      expect(
        qualificationOptions([4, 4, 4, 3]).every((o) => o.bestNext <= 3),
        isTrue,
      );
      expect(qualificationOptions([3]).every((o) => o.qualified >= 2), isTrue);
    });
  });

  group('qualifiers', () {
    test('seed list: rank 1 of every group, then rank 2', () {
      final a = rankIds(['a1', 'a2', 'a3'], strictOrder(['a1', 'a2', 'a3']));
      final b = rankIds(['b1', 'b2', 'b3'], strictOrder(['b1', 'b2', 'b3']));
      final result = qualifiers({'A': a, 'B': b}, perGroup: 2, bestNext: 0);
      expect(result.seeds.map((s) => s.source), [
        'group:A:1',
        'group:B:1',
        'group:A:2',
        'group:B:2',
      ]);
      // Identical groups: winners and runners-up are tied across groups.
      expect(result.blockingTies, [
        {'a1', 'b1'},
        {'a2', 'b2'},
      ]);
    });

    test(
      'cross-group tie between two group winners blocks; manualRanks clear it',
      () {
        final a = rankIds(['a1', 'a2', 'a3'], strictOrder(['a1', 'a2', 'a3']));
        final b = rankIds(['b1', 'b2', 'b3'], strictOrder(['b1', 'b2', 'b3']));
        final result = qualifiers({'A': a, 'B': b}, perGroup: 1, bestNext: 0);
        expect(result.blockingTies, [
          {'a1', 'b1'},
        ]);
        final manual = qualifiers(
          {'A': a, 'B': b},
          perGroup: 1,
          bestNext: 0,
          crossRanks: {'a1': 2, 'b1': 1},
        );
        expect(manual.blockingTies, isEmpty);
        expect(manual.seeds.map((s) => s.teamId), ['b1', 'a1']);
      },
    );

    test('a tie between two eliminated teams does not block', () {
      // Group of 4 next to a group of 3: the tie among x, y, z decides nothing.
      final cycle = [
        m('w', 'x', 3, 0),
        m('w', 'y', 3, 0),
        m('w', 'z', 3, 0),
        m('x', 'y', 3, 0),
        m('y', 'z', 3, 0),
        m('z', 'x', 3, 0),
      ];
      final g = rankIds(['w', 'x', 'y', 'z'], cycle);
      expect(g.map((r) => r.equalToPrevious), [false, false, true, true]);
      final ids = ['p', 'q', 'r'];
      final other = rankIds(ids, strictOrder(ids));
      final result = qualifiers({'A': g, 'B': other}, perGroup: 1, bestNext: 0);
      expect(result.blockingTies.where((t) => t.contains('x')), isEmpty);
    });

    test(
      'a group tie across the qualification line blocks; manualRanks clear it',
      () {
        final cycle = [
          m('w', 'x', 3, 0),
          m('w', 'y', 3, 0),
          m('w', 'z', 3, 0),
          m('x', 'y', 3, 0),
          m('y', 'z', 3, 0),
          m('z', 'x', 3, 0),
        ];
        final ids = ['w', 'x', 'y', 'z'];
        final g = rankIds(ids, cycle);
        final result = qualifiers({'A': g}, perGroup: 2, bestNext: 0);
        expect(result.blockingTies, [
          {'x', 'y', 'z'},
        ]);
        final resolved = rankIds(ids, cycle, manual: {'x': 1, 'y': 2, 'z': 3});
        expect(
          qualifiers({'A': resolved}, perGroup: 2, bestNext: 0).blockingTies,
          isEmpty,
        );
      },
    );

    test(
      'best-next pool: tie between two pool teams blocks, manualRanks clear it',
      () {
        List<RankedRow> grp(String p) {
          final ids = ['${p}1', '${p}2', '${p}3'];
          return rankIds(ids, strictOrder(ids));
        }

        final groups = {'A': grp('a'), 'B': grp('b'), 'C': grp('c')};
        // Rank-1 teams are all equal across groups (3 groups), k = 1 of rank 2: all equal.
        final result = qualifiers(groups, perGroup: 1, bestNext: 1);
        expect(
          result.blockingTies.any(
            (t) => t.length == 3 && t.containsAll({'a2', 'b2', 'c2'}),
          ),
          isTrue,
        );
        final manual = qualifiers(
          groups,
          perGroup: 1,
          bestNext: 1,
          crossRanks: {'a1': 1, 'b1': 2, 'c1': 3, 'a2': 3, 'b2': 1, 'c2': 2},
        );
        expect(manual.blockingTies, isEmpty);
        expect(
          manual.seeds.last,
          const SeedEntry(teamId: 'b2', source: 'best:2:1'),
        );
      },
    );

    test('15 teams in 4, 4, 4, 3: runner-ups are compared without the 4th-placed results', () {
      // Group sizes 4, 4, 4, 3. Each runner-up (rank 2) beats rank 3 and 4 by 3:0 and loses to
      // rank 1 by 3:0, except group D (3 teams): runner-up beats rank 3 only.
      List<Match> grp(String p, int n, {int vsFourth = 0}) {
        final ids = [for (var i = 1; i <= n; i++) '$p$i'];
        return strictOrder(ids);
      }

      // A2 beats A4 only 3:0 -> a 4-team runner-up has 9 points; the 3-team runner-up 6.
      final ga = grp('a', 4);
      final gb = grp('b', 4);
      final gc = grp('c', 4);
      final gd = grp('d', 3);
      List<RankedRow> r(String p, int n, List<Match> ms) =>
          rankIds([for (var i = 1; i <= n; i++) '$p$i'], ms);
      final groups = {
        'A': r('a', 4, ga),
        'B': r('b', 4, gb),
        'C': r('c', 4, gc),
        'D': r('d', 3, gd),
      };
      final result = qualifiers(groups, perGroup: 1, bestNext: 2);
      // Trimmed: every runner-up has 3 pts after dropping the 4th-placed team (beats the
      // 3rd only); without the dropping the 4-groups' runner-ups would have 6 and D's 3.
      expect(result.seeds.length, 6);
      expect(
        result.blockingTies.any((t) => t.containsAll({'a2', 'b2', 'c2', 'd2'})),
        isTrue,
      );
    });

    test('groups 5, 5, 5 drop nothing: a bigger total wins', () {
      List<RankedRow> grp(String p, {int wins = 0}) {
        final ids = [for (var i = 1; i <= 5; i++) '$p$i'];
        return rankIds(ids, strictOrder(ids));
      }

      // Same results in each group: totals equal -> tied (nothing dropped changes that), and
      // a 2:3 result for the runner-up of A vs the 5th would break the tie only if counted.
      final ids = [for (var i = 1; i <= 5; i++) 'a$i'];
      final extra = strictOrder(ids)
        ..removeWhere((x) => x.id == 'a2-a5')
        ..add(m('a2', 'a5', 3, 2));
      final groups = {'A': rankIds(ids, extra), 'B': grp('b'), 'C': grp('c')};
      final result = qualifiers(groups, perGroup: 1, bestNext: 1);
      // a2 has 2 points less than b2 and c2 in total (3:2 vs 3:0): with nothing dropped the
      // pool tie is b2 vs c2 for the single place, a2 is behind.
      expect(result.seeds.last.teamId, anyOf('b2', 'c2'));
      expect(
        result.blockingTies.any((t) => t.containsAll({'b2', 'c2'})),
        isTrue,
      );
    });
  });

  group('qualifiers validations', () {
    List<RankedRow> strict(String p, int n) {
      final ids = [for (var i = 1; i <= n; i++) '$p$i'];
      return rankIds(ids, strictOrder(ids));
    }

    test('bestNext equal to the number of groups is rejected', () {
      final ids = ['a1', 'a2', 'a3'];
      final g = rankIds(ids, strictOrder(ids));
      expect(
        () => qualifiers({'A': g, 'B': g}, perGroup: 1, bestNext: 2),
        throwsArgumentError,
      );
    });

    test('groups of different sizes need the matches of the bigger group', () {
      final big = rankIds([
        'a1',
        'a2',
        'a3',
        'a4',
      ], strictOrder(['a1', 'a2', 'a3', 'a4']));
      final stripped = [
        for (final r in big)
          RankedRow(
            row: r.row,
            rank: r.rank,
            equalToPrevious: r.equalToPrevious,
          ),
      ];
      final small = strict('d', 3);
      expect(
        () => qualifiers({'A': stripped, 'D': small}, perGroup: 1, bestNext: 0),
        throwsArgumentError,
      );
      expect(
        qualifiers({'A': big, 'D': small}, perGroup: 1, bestNext: 0).seeds,
        hasLength(2),
      );
    });

    test('counts outside the allowed range are rejected', () {
      final a = strict('a', 3);
      final b = strict('b', 3);
      expect(
        () => qualifiers({'A': a, 'B': b}, perGroup: 3, bestNext: 0),
        throwsArgumentError,
      );
      expect(
        () => qualifiers({'A': a}, perGroup: 1, bestNext: 0),
        throwsArgumentError,
      );
      expect(() => playoffQualifiers(a, 1), throwsArgumentError);
    });

    test(
      'KG: rows without groupMatches are accepted when nothing is trimmed',
      () {
        List<RankedRow> strip(List<RankedRow> rows) => [
          for (final r in rows) RankedRow(row: r.row, rank: r.rank),
        ];
        final a = strip(strict('a', 3));
        final b = strip(strict('b', 3));
        expect(
          qualifiers({'A': a, 'B': b}, perGroup: 1, bestNext: 0).seeds,
          hasLength(2),
        );
        // A bigger group where nothing is played yet.
        final x = strip(rankIds(['x1', 'x2', 'x3', 'x4'], const []));
        expect(
          qualifiers({'X': x, 'B': b}, perGroup: 1, bestNext: 0).seeds,
          hasLength(2),
        );
      },
    );
  });

  group('playoffQualifiers', () {
    test('top n with table sources; tie across the line blocks', () {
      final ids = ['a', 'b', 'c', 'd'];
      final cycle = [
        m('a', 'b', 3, 0),
        m('b', 'c', 3, 0),
        m('c', 'a', 3, 0),
        m('a', 'd', 3, 0),
        m('b', 'd', 3, 0),
        m('c', 'd', 3, 0),
      ];
      final table = rankIds(ids, cycle);
      final two = playoffQualifiers(table, 2);
      expect(two.seeds.map((s) => s.source), ['table:1', 'table:2']);
      expect(two.blockingTies, [
        {'a', 'b', 'c'},
      ]);
      expect(playoffQualifiers(table, 4).blockingTies, hasLength(1));
      final clear = rankIds(ids, strictOrder(ids));
      expect(playoffQualifiers(clear, 3).blockingTies, isEmpty);
    });

    test('a tie below the line does not block', () {
      final ids = ['v', 'w', 'x', 'y', 'z'];
      final cycle = [
        for (final top in ['v', 'w'])
          for (final low in ['x', 'y', 'z']) m(top, low, 3, 0),
        m('v', 'w', 3, 0),
        m('x', 'y', 3, 0),
        m('y', 'z', 3, 0),
        m('z', 'x', 3, 0),
      ];
      expect(playoffQualifiers(rankIds(ids, cycle), 2).blockingTies, isEmpty);
    });
  });
}
