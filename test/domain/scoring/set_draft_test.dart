import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/scoring/set_draft.dart';

void main() {
  group('SetDraft.parseScore (legacy parseInt)', () {
    final vectors = <(String, int?)>[
      ('25', 25),
      (' 25 ', 25),
      ('0', 0),
      ('99', 99),
      ('', null),
      ('   ', null),
      ('abc', null),
      ('12abc', 12),
      ('+7', 7),
      ('-5', -5),
    ];
    for (final (text, expected) in vectors) {
      test('"$text" -> $expected', () {
        expect(SetDraft.parseScore(text), expected);
      });
    }
  });

  test('fromText parses both sides and keeps empty as null', () {
    final filled = SetDraft.fromText(home: '25', away: ' 23 ');
    expect(filled.home, 25);
    expect(filled.away, 23);

    final half = SetDraft.fromText(home: '', away: '20');
    expect(half.home, isNull);
    expect(half.away, 20);
  });
}
