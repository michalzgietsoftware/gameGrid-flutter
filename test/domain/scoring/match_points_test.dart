import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/scoring/match_points.dart';

void main() {
  group('matchPoints', () {
    final vectors = <(int, int, int)>[
      (3, 0, 3),
      (3, 1, 3),
      (3, 2, 2),
      (2, 3, 1),
      (1, 3, 0),
      (0, 3, 0),
    ];
    for (final (won, lost, points) in vectors) {
      test('$won:$lost -> $points points', () {
        expect(matchPoints(setsWon: won, setsLost: lost), points);
      });
    }

    Matcher errorWithMessage(String message) => throwsA(
      isA<ArgumentError>().having((e) => e.message, 'message', message),
    );

    test('negative counts throw with the legacy message', () {
      expect(
        () => matchPoints(setsWon: -1, setsLost: 3),
        errorWithMessage(
          'Invalid volleyball match result: -1:3. Sets cannot be negative.',
        ),
      );
      expect(
        () => matchPoints(setsWon: 3, setsLost: -2),
        errorWithMessage(
          'Invalid volleyball match result: 3:-2. Sets cannot be negative.',
        ),
      );
    });

    test('no team with 3 sets throws', () {
      expect(
        () => matchPoints(setsWon: 2, setsLost: 2),
        errorWithMessage(
          'Invalid volleyball match result: 2:2. One team must win 3 sets.',
        ),
      );
      expect(() => matchPoints(setsWon: 0, setsLost: 0), throwsArgumentError);
    });

    test('3:3 and totals outside 3..5 throw', () {
      expect(
        () => matchPoints(setsWon: 3, setsLost: 3),
        errorWithMessage(
          'Invalid volleyball match result: 3:3. Total sets must be 3, 4, or 5.',
        ),
      );
      expect(
        () => matchPoints(setsWon: 3, setsLost: 5),
        errorWithMessage(
          'Invalid volleyball match result: 3:5. Total sets must be 3, 4, or 5.',
        ),
      );
    });
  });

  group('isValidFinalScore', () {
    test('accepts exactly 3:0, 3:1, 3:2, 2:3, 1:3 and 0:3', () {
      const accepted = [(3, 0), (3, 1), (3, 2), (2, 3), (1, 3), (0, 3)];
      for (final (home, away) in accepted) {
        expect(isValidFinalScore(home, away), isTrue, reason: '$home:$away');
      }
    });

    test('rejects every other pair in and around the table', () {
      const rejected = [
        (0, 0),
        (1, 1),
        (2, 2),
        (3, 3),
        (3, 4),
        (4, 0),
        (2, 1),
        (1, 2),
        (0, 2),
        (0, 4),
        (3, -1),
        (-1, 3),
      ];
      for (final (home, away) in rejected) {
        expect(isValidFinalScore(home, away), isFalse, reason: '$home:$away');
      }
    });
  });

  group('isCountedFinalScore and standingsPoints (best of 3, S158)', () {
    test('best of 5 and best of 3 results are counted, others are not', () {
      const counted = [(3, 0), (3, 2), (0, 3), (2, 0), (2, 1), (1, 2), (0, 2)];
      for (final (home, away) in counted) {
        expect(isCountedFinalScore(home, away), isTrue, reason: '$home:$away');
      }
      const rejected = [(2, 2), (3, 3), (0, 0), (1, 1), (4, 0), (-1, 2)];
      for (final (home, away) in rejected) {
        expect(isCountedFinalScore(home, away), isFalse, reason: '$home:$away');
      }
    });

    test('points follow the SQL table for both formats', () {
      const table = [
        (3, 0, 3),
        (3, 1, 3),
        (3, 2, 2),
        (2, 3, 1),
        (1, 3, 0),
        (0, 3, 0),
        (2, 0, 3),
        (2, 1, 2),
        (1, 2, 1),
        (0, 2, 0),
      ];
      for (final (won, lost, points) in table) {
        expect(
          standingsPoints(setsWon: won, setsLost: lost),
          points,
          reason: '$won:$lost',
        );
      }
    });
  });
}
