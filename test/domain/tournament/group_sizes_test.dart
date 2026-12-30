import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/tournament/group_sizes.dart';

/// The outcome as one comparable value: the sizes, or the name of the refusal.
Object outcome(GroupSizesResult result) => switch (result) {
  GroupSizesOk(:final sizes) => sizes,
  GroupSizesRefused(:final error) => error.name,
};

void main() {
  group('groupSizes (S146 acceptance criterion 1)', () {
    test('15 teams in 4 groups are 4, 4, 4, 3', () {
      expect(outcome(groupSizes(15, 4)), [4, 4, 4, 3]);
    });

    test('15 teams in 6 groups are refused: a group of 2', () {
      expect(outcome(groupSizes(15, 6)), 'groupTooSmall');
    });

    test('17 teams in 4 groups are 5, 4, 4, 4', () {
      expect(outcome(groupSizes(17, 4)), [5, 4, 4, 4]);
    });

    test('64 teams in 8 groups are eight groups of 8', () {
      expect(outcome(groupSizes(64, 8)), List.filled(8, 8));
    });

    test('65 teams are refused: too many teams', () {
      expect(outcome(groupSizes(65, 8)), 'tooManyTeams');
    });

    test('3 teams are refused: too few teams', () {
      expect(outcome(groupSizes(3, 1)), 'tooFewTeams');
    });

    test('20 teams in 2 groups are refused: a group of 10', () {
      expect(outcome(groupSizes(20, 2)), 'groupTooLarge');
    });

    test('zero groups are refused', () {
      expect(outcome(groupSizes(15, 0)), 'noGroups');
    });

    test('64 teams in 16 groups are sixteen groups of 4 (the limit)', () {
      expect(outcome(groupSizes(64, 16)), List.filled(16, 4));
    });

    test('64 teams in 17 groups are refused: too many groups', () {
      expect(outcome(groupSizes(64, 17)), 'tooManyGroups');
    });

    test('the group count is checked before the team count', () {
      expect(outcome(groupSizes(3, 17)), 'tooManyGroups');
    });

    test('the sizes are unmodifiable', () {
      final result = groupSizes(15, 4);
      expect(result, isA<GroupSizesOk>());
      expect(
        () => (result as GroupSizesOk).sizes.add(1),
        throwsUnsupportedError,
      );
    });
  });

  group('groupSizes properties', () {
    test(
      'sizes sum to the teams, differ by at most one, extra teams first',
      () {
        for (
          var teams = minTournamentTeams;
          teams <= maxTournamentTeams;
          teams++
        ) {
          for (var groups = 1; groups <= teams; groups++) {
            final result = groupSizes(teams, groups);
            if (result is! GroupSizesOk) continue;
            final sizes = result.sizes;
            expect(sizes.length, groups, reason: '$teams/$groups');
            expect(
              sizes.reduce((a, b) => a + b),
              teams,
              reason: '$teams/$groups',
            );
            expect(
              sizes.reduce((a, b) => a > b ? a : b) -
                  sizes.reduce((a, b) => a < b ? a : b),
              lessThanOrEqualTo(1),
              reason: '$teams/$groups',
            );
            for (var i = 1; i < sizes.length; i++) {
              expect(sizes[i], lessThanOrEqualTo(sizes[i - 1]));
            }
            for (final size in sizes) {
              expect(size, inInclusiveRange(minGroupSize, maxGroupSize));
            }
          }
        }
      },
    );
  });

  group('validGroupCounts', () {
    test('9 teams: 1 group breaks the maximum, 4 groups break the minimum', () {
      expect(validGroupCounts(9), [2, 3]);
    });

    test('15 teams: 2 to 5 groups', () {
      expect(validGroupCounts(15), [2, 3, 4, 5]);
    });

    test('no counts for fewer than 4 or more than 64 teams', () {
      expect(validGroupCounts(3), isEmpty);
      expect(validGroupCounts(65), isEmpty);
    });

    test('64 teams: 8 to 16 groups, never 17 or more (S146 Q9 limit)', () {
      expect(validGroupCounts(64), [for (var g = 8; g <= 16; g++) g]);
    });

    test('48 teams: 6 to 16 groups', () {
      expect(validGroupCounts(48), [for (var g = 6; g <= 16; g++) g]);
    });

    test('no count above maxGroups for any team count', () {
      expect(maxGroups, 16);
      for (
        var teams = minTournamentTeams;
        teams <= maxTournamentTeams;
        teams++
      ) {
        expect(
          validGroupCounts(teams).every((g) => g <= maxGroups),
          isTrue,
          reason: '$teams teams',
        );
      }
    });
  });

  group('validateDrawOptions (S146 acceptance criterion 3)', () {
    final teams = List.generate(15, (i) => 'team-$i');

    test('valid options return null', () {
      expect(validateDrawOptions(teams, 4, {'team-0', 'team-1'}), isNull);
      expect(validateDrawOptions(teams, 4, <String>{}), isNull);
    });

    test('more seeded teams than groups is refused', () {
      expect(
        validateDrawOptions(teams, 2, {'team-0', 'team-1', 'team-2'}),
        DrawOptionsError.tooManySeeded,
      );
    });

    test('a seeded team outside the league is refused', () {
      expect(
        validateDrawOptions(teams, 4, {'team-0', 'other-team'}),
        DrawOptionsError.unknownTeam,
      );
    });

    test('a group count that does not split the teams is refused', () {
      expect(
        validateDrawOptions(teams, 6, <String>{}),
        DrawOptionsError.invalidGroupCount,
      );
    });

    test('a group count above 16 is invalidGroupCount (S146 fix)', () {
      final many = List.generate(64, (i) => 'team-$i');
      expect(
        validateDrawOptions(many, 17, <String>{}),
        DrawOptionsError.invalidGroupCount,
      );
      expect(validateDrawOptions(many, 16, <String>{}), isNull);
    });
  });

  group('groupName', () {
    test('index 0 is A and index 15 is P', () {
      expect(groupName(0), 'A');
      expect(groupName(1), 'B');
      expect(groupName(15), 'P');
    });

    test('an index outside 0 to 15 throws a RangeError', () {
      expect(() => groupName(-1), throwsRangeError);
      expect(() => groupName(16), throwsRangeError);
    });
  });

  group('shared vectors (test/contract/group_sizes_vectors.json)', () {
    final file = jsonDecode(
      File('test/contract/group_sizes_vectors.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final cases = (file['cases'] as List).cast<Map<String, dynamic>>();

    test('the file has cases', () {
      expect(cases, isNotEmpty);
    });

    for (final c in cases) {
      final teams = c['teams'] as int;
      final groups = c['groups'] as int;
      final expected = c.containsKey('sizes')
          ? (c['sizes'] as List).cast<int>()
          : c['error'] as String;
      test('$teams teams in $groups groups -> $expected', () {
        expect(outcome(groupSizes(teams, groups)), expected);
      });
    }
  });
}
