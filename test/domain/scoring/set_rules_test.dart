import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/scoring/set_rules.dart';

void main() {
  // Literal vectors: (home, away, isFifthSet, expected error or null).
  final vectors = <(int, int, bool, SetErrorCode?)>[
    // Regular set, target 25.
    (25, 23, false, null),
    (23, 25, false, null),
    (25, 0, false, null),
    (26, 24, false, null),
    (24, 26, false, null),
    (28, 26, false, null),
    (30, 28, false, null),
    (25, 24, false, SetErrorCode.leadTooSmall),
    (26, 25, false, SetErrorCode.leadTooSmall),
    (27, 24, false, SetErrorCode.deuceMustBeTwo),
    (26, 22, false, SetErrorCode.deuceMustBeTwo),
    (25, 25, false, SetErrorCode.equalScores),
    (0, 0, false, SetErrorCode.equalScores),
    (24, 22, false, SetErrorCode.belowTarget),
    (15, 13, false, SetErrorCode.belowTarget),
    // Fifth set, target 15.
    (15, 13, true, null),
    (13, 15, true, null),
    (15, 0, true, null),
    (16, 14, true, null),
    (25, 23, true, null),
    (15, 14, true, SetErrorCode.leadTooSmall),
    (25, 20, true, SetErrorCode.deuceMustBeTwo),
    (14, 12, true, SetErrorCode.belowTarget),
    (25, 25, true, SetErrorCode.equalScores),
  ];

  group('validateSet literal vectors', () {
    for (final (home, away, fifth, expected) in vectors) {
      test('$home:$away fifth=$fifth -> ${expected?.name ?? 'valid'}', () {
        expect(validateSet(home, away, isFifthSet: fifth), expected);
      });
    }
  });

  test('the same score is judged by the fourth-set and fifth-set targets', () {
    // 15:13 is a valid fifth set but a regular set that stops below 25.
    expect(validateSet(15, 13, isFifthSet: true), isNull);
    expect(validateSet(15, 13, isFifthSet: false), SetErrorCode.belowTarget);
    // 25:20 is a valid regular set but a deuce error in the fifth set.
    expect(validateSet(25, 20, isFifthSet: false), isNull);
    expect(validateSet(25, 20, isFifthSet: true), SetErrorCode.deuceMustBeTwo);
  });

  test('target constants match the legacy rules', () {
    expect(setTargetPoints, 25);
    expect(fifthSetTargetPoints, 15);
  });
}
