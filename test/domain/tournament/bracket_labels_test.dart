import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/tournament/bracket_labels.dart';

void main() {
  group('roundName', () {
    test('places left to names', () {
      expect(roundName(2), RoundName.final_);
      expect(roundName(4), RoundName.semifinal);
      expect(roundName(8), RoundName.quarterfinal);
      expect(roundName(16), RoundName.roundOf16);
      expect(roundName(32), RoundName.roundOf32);
      expect(roundName(64), RoundName.roundOf64);
    });

    test('thirdPlace has a stable key', () {
      expect(RoundName.thirdPlace.key, 'thirdPlace');
    });

    test('any other number is refused', () {
      for (final n in [0, 1, 3, 6, 128, -2]) {
        expect(() => roundName(n), throwsArgumentError);
      }
    });
  });

  group('nodeLabel', () {
    test('parses every source code to its label', () {
      expect(
        nodeLabel('winner:2:1'),
        isA<WinnerLabel>().having((l) => l.round, 'round', 2),
      );
      expect(
        nodeLabel('loser:3:2'),
        isA<LoserLabel>().having((l) => l.position, 'position', 2),
      );
      expect(
        nodeLabel('group:A:1'),
        isA<GroupRankLabel>().having((l) => l.group, 'group', 'A'),
      );
      expect(
        nodeLabel('best:3:1'),
        isA<BestRankLabel>().having((l) => l.rank, 'rank', 3),
      );
      expect(
        nodeLabel('table:5'),
        isA<TablePlaceLabel>().having((l) => l.place, 'place', 5),
      );
      expect(
        nodeLabel('seed:3'),
        isA<SeedLabel>().having((l) => l.seed, 'seed', 3),
      );
      expect(nodeLabel('bye'), isA<ByeLabel>());
    });

    test('round-trips every code', () {
      const codes = [
        'winner:2:1',
        'winner:1:32',
        'loser:5:2',
        'group:A:1',
        'group:P:7',
        'best:3:1',
        'best:4:12',
        'table:5',
        'table:16',
        'seed:3',
        'seed:64',
        'seed:999',
        'bye',
      ];
      for (final c in codes) {
        expect(nodeLabel(c).code, c);
      }
    });

    test('an unknown or malformed code throws FormatException', () {
      for (final c in [
        '',
        'foo',
        'foo:1',
        'bye:1',
        'seed',
        'seed:x',
        'seed:0',
        'seed:03',
        'seed:-1',
        'seed:1:2',
        'winner:1',
        'winner:1:x',
        'group:Q:1',
        'group:a:1',
        'group:A',
        'best:3',
        'table:',
        'Winner:1:1',
        'seed:1000',
        'table:5:1',
        'winner:1:1:1',
        'loser:1:1:1',
        'best:3:1:1',
        'group:A:1:1',
      ]) {
        expect(() => nodeLabel(c), throwsFormatException, reason: c);
      }
    });
  });
}
