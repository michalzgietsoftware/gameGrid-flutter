import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/schedule/match_pair.dart';
import 'package:game_grid/domain/schedule/round_robin.dart';

/// Parses a compact vector: each two letters are home then away, e.g. 'DA CB' -> D vs A, C vs B.
List<MatchPair> pairs(String vector) => [
  for (final token in vector.split(' '))
    MatchPair(homeTeamId: token[0], awayTeamId: token[1]),
];

List<String> ids(int count) =>
    List.generate(count, (i) => String.fromCharCode(0x41 + i));

void main() {
  group('generateDoubleRoundRobin literal vectors', () {
    test(
      '4 teams [A,B,C,D]: first and second leg match the legacy algorithm',
      () {
        final matches = generateDoubleRoundRobin(['A', 'B', 'C', 'D']);
        expect(matches, [
          // First leg (circle method, even rounds swap home/away).
          ...pairs('DA CB AC DB BA DC'),
          // Second leg: same order, home and away swapped.
          ...pairs('AD BC CA BD AB CD'),
        ]);
      },
    );

    test('4 teams: single round robin is the first leg', () {
      expect(
        generateSingleRoundRobin(['A', 'B', 'C', 'D']),
        pairs('DA CB AC DB BA DC'),
      );
    });

    test('2 teams: one round, one match each way', () {
      expect(generateDoubleRoundRobin(['A', 'B']), pairs('BA AB'));
    });

    test('3 teams (bye): first leg and second leg', () {
      expect(
        generateDoubleRoundRobin(['A', 'B', 'C']),
        pairs('CB AC BA BC CA AB'),
      );
    });

    test('5 teams (bye): all 20 matches in order', () {
      expect(
        generateDoubleRoundRobin(['A', 'B', 'C', 'D', 'E']),
        pairs(
          'EB DC AE BC DA CE AC DB BA ED '
          'BE CD EA CB AD EC CA BD AB DE',
        ),
      );
    });

    test('6 teams: all 30 matches in order', () {
      expect(
        generateDoubleRoundRobin(['A', 'B', 'C', 'D', 'E', 'F']),
        pairs(
          'FA EB DC AE FD BC DA CE BF AC DB EF BA FC ED AF BE CD EA DF '
          'CB AD EC FB CA BD FE AB CF DE',
        ),
      );
    });

    test('single round robin for 3 teams: the first half of the double', () {
      expect(generateSingleRoundRobin(['A', 'B', 'C']), pairs('CB AC BA'));
    });
  });

  group('generateDoubleRoundRobin properties', () {
    for (final count in [2, 3, 4, 5, 6, 8]) {
      group('$count teams', () {
        final teams = ids(count);
        final matches = generateDoubleRoundRobin(teams);

        test('n * (n - 1) matches', () {
          expect(matches, hasLength(count * (count - 1)));
        });

        test('every ordered pair exactly once', () {
          final ordered = {
            for (final m in matches) (m.homeTeamId, m.awayTeamId),
          };
          expect(ordered, hasLength(count * (count - 1)));
          for (final home in teams) {
            for (final away in teams) {
              if (home == away) continue;
              expect(
                ordered.contains((home, away)),
                isTrue,
                reason: '$home vs $away',
              );
            }
          }
        });

        test('every unordered pair exactly twice, once at each home', () {
          final counts = <String, int>{};
          for (final m in matches) {
            final key = ([m.homeTeamId, m.awayTeamId]..sort()).join();
            counts[key] = (counts[key] ?? 0) + 1;
          }
          expect(counts.values.every((c) => c == 2), isTrue);
          expect(counts, hasLength(count * (count - 1) ~/ 2));
        });

        test('each team hosts and visits n - 1 times', () {
          for (final team in teams) {
            final home = matches.where((m) => m.homeTeamId == team).length;
            final away = matches.where((m) => m.awayTeamId == team).length;
            expect(home, count - 1, reason: '$team home');
            expect(away, count - 1, reason: '$team away');
          }
        });

        test('no match has the same team on both sides', () {
          expect(matches.every((m) => m.homeTeamId != m.awayTeamId), isTrue);
        });
      });
    }
  });

  group('generateSingleRoundRobin properties', () {
    for (final count in [2, 3, 4, 5, 6]) {
      test(
        '$count teams: each unordered pair exactly once, n(n-1)/2 matches',
        () {
          final teams = ids(count);
          final matches = generateSingleRoundRobin(teams);
          expect(matches, hasLength(count * (count - 1) ~/ 2));
          final keys = {
            for (final m in matches)
              ([m.homeTeamId, m.awayTeamId]..sort()).join(),
          };
          expect(keys, hasLength(count * (count - 1) ~/ 2));
        },
      );
    }
  });

  group('validation', () {
    test('fewer than two teams: ArgumentError with the legacy message', () {
      for (final input in <List<String>>[
        [],
        ['A'],
      ]) {
        expect(
          () => generateDoubleRoundRobin(input),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              'This scheduling algorithm requires at least 2 teams, but got ${input.length}',
            ),
          ),
        );
        expect(
          () => generateSingleRoundRobin(input),
          throwsA(isA<ArgumentError>()),
        );
      }
    });

    test('an empty id: ArgumentError with the legacy message', () {
      expect(
        () => generateDoubleRoundRobin(['A', '']),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            'All team IDs must be non-empty strings',
          ),
        ),
      );
      expect(
        () => generateSingleRoundRobin(['', 'B', 'C']),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('the input list is not mutated', () {
      final input = List<String>.unmodifiable(['A', 'B', 'C', 'D', 'E']);
      generateDoubleRoundRobin(input);
      generateSingleRoundRobin(input);
      expect(input, ['A', 'B', 'C', 'D', 'E']);
    });
  });

  group('MatchPair', () {
    test('equality and hashCode by both ids in order', () {
      const a = MatchPair(homeTeamId: 'A', awayTeamId: 'B');
      const same = MatchPair(homeTeamId: 'A', awayTeamId: 'B');
      const swapped = MatchPair(homeTeamId: 'B', awayTeamId: 'A');
      expect(a, same);
      expect(a.hashCode, same.hashCode);
      expect(a == swapped, isFalse);
    });

    test('toString names both teams', () {
      const a = MatchPair(homeTeamId: 'A', awayTeamId: 'B');
      expect(a.toString(), contains('A'));
      expect(a.toString(), contains('B'));
    });
  });

  test('30 teams: 870 matches in under 100 ms', () {
    final teams = ids(30);
    final stopwatch = Stopwatch()..start();
    final matches = generateDoubleRoundRobin(teams);
    stopwatch.stop();
    expect(matches, hasLength(870));
    expect(stopwatch.elapsed, lessThan(const Duration(milliseconds: 100)));
  });
}
