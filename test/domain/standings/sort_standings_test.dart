import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/standings/sort_standings.dart';
import 'package:game_grid/domain/standings/standing_row.dart';

/// A row with only the sort keys relevant: played, wins and losses are zero.
StandingRow row(
  String name, {
  required int points,
  required int setsWon,
  required int setsLost,
  String? id,
}) => StandingRow(
  teamId: id ?? name,
  teamName: name,
  played: 0,
  wins: 0,
  losses: 0,
  points: points,
  setsWon: setsWon,
  setsLost: setsLost,
);

List<String> names(List<StandingRow> rows) =>
    rows.map((r) => r.teamName).toList();

void main() {
  group('StandingRow.setRatio', () {
    test('quotient when sets were lost', () {
      expect(row('X', points: 0, setsWon: 6, setsLost: 2).setRatio, 3.0);
      expect(row('X', points: 0, setsWon: 5, setsLost: 7).setRatio, 5 / 7);
    });

    test('infinity when no set was lost and at least one was won', () {
      expect(
        row('X', points: 0, setsWon: 3, setsLost: 0).setRatio,
        double.infinity,
      );
    });

    test('zero when no set was won and none lost (0:0)', () {
      expect(row('X', points: 0, setsWon: 0, setsLost: 0).setRatio, 0);
    });

    test('zero when sets were lost but none won', () {
      expect(row('X', points: 0, setsWon: 0, setsLost: 4).setRatio, 0);
    });
  });

  group('sortStandings', () {
    // Vectors ported from docs/legacy/reference-code/services/standings.service.test.ts
    // (sortStandings tests 1 to 9). The legacy random 30-team case is replaced below by a
    // deterministic one.

    test('points descending is the primary key', () {
      final sorted = sortStandings([
        row('Team A', points: 5, setsWon: 5, setsLost: 7),
        row('Team B', points: 9, setsWon: 9, setsLost: 0),
        row('Team C', points: 7, setsWon: 7, setsLost: 4),
      ]);
      expect(names(sorted), ['Team B', 'Team C', 'Team A']);
    });

    test('set ratio descending when points are equal', () {
      // Ratios: B 6.0, A 3.0, C 2.0.
      final sorted = sortStandings([
        row('Team A', points: 6, setsWon: 6, setsLost: 2),
        row('Team B', points: 6, setsWon: 6, setsLost: 1),
        row('Team C', points: 6, setsWon: 6, setsLost: 3),
      ]);
      expect(names(sorted), ['Team B', 'Team A', 'Team C']);
    });

    test('team name ascending when points and ratio are equal', () {
      final sorted = sortStandings([
        row('Zebras', points: 6, setsWon: 6, setsLost: 2),
        row('Alphas', points: 6, setsWon: 6, setsLost: 2),
        row('Middles', points: 6, setsWon: 6, setsLost: 2),
      ]);
      expect(names(sorted), ['Alphas', 'Middles', 'Zebras']);
    });

    test(
      'a team with no sets lost (infinite ratio) ranks above a finite ratio',
      () {
        final sorted = sortStandings([
          row('Team B', points: 6, setsWon: 6, setsLost: 1),
          row('Team A', points: 6, setsWon: 6, setsLost: 0),
        ]);
        expect(names(sorted), ['Team A', 'Team B']);
      },
    );

    test('several teams with no sets lost are ordered by name', () {
      final sorted = sortStandings([
        row('Zulu', points: 3, setsWon: 3, setsLost: 0),
        row('Alpha', points: 3, setsWon: 3, setsLost: 0),
      ]);
      expect(names(sorted), ['Alpha', 'Zulu']);
    });

    test('a complex real-world table', () {
      // Ratios: Phoenix inf, Titans 13/5, Hurricanes 11/8 = 1.375, Eagles 10/10 = 1.0, Dragons 5/13.
      // Points 15, 11, 8, 8, 3: Hurricanes and Eagles tie on points, Hurricanes has the better ratio.
      final sorted = sortStandings([
        row('Hurricanes', points: 8, setsWon: 11, setsLost: 8),
        row('Titans', points: 11, setsWon: 13, setsLost: 5),
        row('Eagles', points: 8, setsWon: 10, setsLost: 10),
        row('Phoenix', points: 15, setsWon: 15, setsLost: 0),
        row('Dragons', points: 3, setsWon: 5, setsLost: 13),
      ]);
      expect(names(sorted), [
        'Phoenix',
        'Titans',
        'Hurricanes',
        'Eagles',
        'Dragons',
      ]);
    });

    test('name tie-break ignores letter case', () {
      final sorted = sortStandings([
        row('beta', points: 3, setsWon: 3, setsLost: 0),
        row('ALPHA', points: 3, setsWon: 3, setsLost: 0),
        row('Gamma', points: 3, setsWon: 3, setsLost: 0),
      ]);
      expect(names(sorted), ['ALPHA', 'beta', 'Gamma']);
    });

    test('Polish letters: plain lowercase code-unit compare, not localeCompare (Q-13)', () {
      // Documented behaviour. Lowercased, 'ł' (U+0142), 'ą' (U+0105) and 'ó' (U+00F3) are
      // above 'z' (U+007A), so 'Ąbc' and 'Łódź' sort after 'Zebra' ('ą' before 'ł'). A
      // locale-aware compare files them next to their base letters instead. Accepted per the
      // spec's Q-13 recommendation.
      final sorted = sortStandings([
        row('Łódź', points: 3, setsWon: 3, setsLost: 0),
        row('Zebra', points: 3, setsWon: 3, setsLost: 0),
        row('Ania', points: 3, setsWon: 3, setsLost: 0),
        row('Ąbc', points: 3, setsWon: 3, setsLost: 0),
      ]);
      expect(names(sorted), ['Ania', 'Zebra', 'Ąbc', 'Łódź']);
    });

    test('Polish names with plain ASCII letters compare as usual', () {
      final sorted = sortStandings([
        row('Olsztyn', points: 3, setsWon: 3, setsLost: 0),
        row('Ostrów', points: 3, setsWon: 3, setsLost: 0),
        row('Opole', points: 3, setsWon: 3, setsLost: 0),
      ]);
      // 'o' < 'ó' by code unit, so Opole and Olsztyn come before Ostrów.
      expect(names(sorted), ['Olsztyn', 'Opole', 'Ostrów']);
    });

    test('0:0 teams have ratio 0 and tie on points, then name', () {
      final sorted = sortStandings([
        row('Zeta', points: 0, setsWon: 0, setsLost: 0),
        row('Eta', points: 0, setsWon: 0, setsLost: 0),
        row('Delta', points: 0, setsWon: 0, setsLost: 5),
      ]);
      // Delta has ratio 0 too (none won), so all three are tied on the first two keys.
      expect(names(sorted), ['Delta', 'Eta', 'Zeta']);
    });

    test('a 0:0 team ranks below a team with any positive ratio at equal points', () {
      final sorted = sortStandings([
        row('Aaa', points: 0, setsWon: 0, setsLost: 0),
        row('Zzz', points: 0, setsWon: 1, setsLost: 9),
      ]);
      // Zzz has ratio 1/9 > 0, so it ranks above the 0:0 team despite the name.
      expect(names(sorted), ['Zzz', 'Aaa']);
    });

    test('equal on all keys keeps input order (stable)', () {
      final rows = [
        row('team', points: 3, setsWon: 3, setsLost: 0, id: 'first'),
        row('Team', points: 3, setsWon: 3, setsLost: 0, id: 'second'),
        row('TEAM', points: 3, setsWon: 3, setsLost: 0, id: 'third'),
      ];
      final sorted = sortStandings(rows);
      expect(sorted.map((r) => r.teamId), ['first', 'second', 'third']);
    });

    test('empty and single-team lists', () {
      expect(sortStandings(const []), isEmpty);
      final solo = row('Solo', points: 0, setsWon: 0, setsLost: 0);
      expect(sortStandings([solo]), [solo]);
    });

    test('does not mutate the input and returns a new list', () {
      final rows = [
        row('Team B', points: 3, setsWon: 3, setsLost: 0),
        row('Team A', points: 3, setsWon: 3, setsLost: 0),
      ];
      final before = List<StandingRow>.of(rows);

      final sorted = sortStandings(rows);

      expect(rows, before);
      expect(identical(sorted, rows), isFalse);
      expect(names(sorted), ['Team A', 'Team B']);
    });

    test(
      '30 teams: result is ordered by every adjacent pair and keeps all teams',
      () {
        // Deterministic replacement for the legacy random 30-team case (max teams per PRD).
        final rows = [
          for (var i = 0; i < 30; i++)
            row(
              'Team ${String.fromCharCode(65 + (i % 26))}${i ~/ 26}',
              points: (i * 7) % 11,
              setsWon: (i * 13) % 40,
              setsLost: (i * 5) % 30,
              id: 'team-$i',
            ),
        ];

        final sorted = sortStandings(rows);

        expect(sorted, hasLength(30));
        expect(
          sorted.map((r) => r.teamId).toSet(),
          rows.map((r) => r.teamId).toSet(),
        );
        for (var i = 0; i < sorted.length - 1; i++) {
          final a = sorted[i];
          final b = sorted[i + 1];
          expect(a.points, greaterThanOrEqualTo(b.points));
          if (a.points == b.points) {
            expect(a.setRatio, greaterThanOrEqualTo(b.setRatio));
            if (a.setRatio == b.setRatio) {
              expect(
                a.teamName.toLowerCase().compareTo(b.teamName.toLowerCase()),
                lessThanOrEqualTo(0),
              );
            }
          }
        }
      },
    );
  });
}
