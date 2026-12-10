import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/scoring/autofill.dart';
import 'package:game_grid/domain/scoring/set_draft.dart';

void main() {
  // Literal vectors: (home, away, setIndex, expected home, expected away).
  final vectors = <(int?, int?, int, int?, int?)>[
    // Regular set, target 25: typed home side, away is filled in.
    (10, null, 0, 10, 25),
    (0, null, 0, 0, 25),
    (23, null, 0, 23, 25),
    (24, null, 0, 24, 26),
    (25, null, 0, 25, null),
    (26, null, 0, 26, null),
    (98, null, 0, 98, null),
    (99, null, 0, 99, null),
    // Regular set, typed away side, home is filled in.
    (null, 10, 1, 25, 10),
    (null, 24, 1, 26, 24),
    (null, 25, 1, null, 25),
    // Fifth set, target 15.
    (null, 14, 4, 16, 14),
    (14, null, 4, 14, 16),
    (13, null, 4, 13, 15),
    (15, null, 4, 15, null),
    (99, null, 4, 99, null),
    // Nothing to fill: both empty, or both filled.
    (null, null, 0, null, null),
    (24, 22, 0, 24, 22),
    (null, null, 4, null, null),
  ];

  for (final (home, away, index, expectedHome, expectedAway) in vectors) {
    test(
      'home $home, away $away, set ${index + 1} -> $expectedHome:$expectedAway',
      () {
        final result = autofill(SetDraft(home: home, away: away), index);
        expect(result.home, expectedHome);
        expect(result.away, expectedAway);
      },
    );
  }

  test('returns the same draft when nothing changes', () {
    const draft = SetDraft(home: 25, away: null);
    expect(identical(autofill(draft, 0), draft), isTrue);
  });
}
