import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/standings/standing_row.dart';

StandingRow sample({int points = 4, int setsWon = 6, int setsLost = 6}) =>
    StandingRow(
      teamId: 'a',
      teamName: 'A',
      played: 3,
      wins: 1,
      losses: 2,
      points: points,
      setsWon: setsWon,
      setsLost: setsLost,
    );

void main() {
  group('StandingRow', () {
    test('value equality and hashCode over all fields', () {
      expect(sample(), sample());
      expect(sample().hashCode, sample().hashCode);
      expect(sample(points: 5), isNot(sample()));
      expect(sample(setsLost: 7), isNot(sample()));
    });

    test('toString names the team and the points', () {
      expect(sample().toString(), contains('A'));
      expect(sample().toString(), contains('pts 4'));
    });
  });
}
