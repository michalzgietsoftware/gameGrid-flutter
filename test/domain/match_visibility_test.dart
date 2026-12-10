import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/match_visibility.dart';
import 'package:game_grid/models/match_detail.dart';

void main() {
  const owner = 'user-owner';
  const other = 'user-other';

  LeagueInfo league({required bool isPublic}) => LeagueInfo(
    id: 'league-1',
    name: 'Friday League',
    seasonName: '2026/27',
    ownerId: owner,
    isPublic: isPublic,
  );

  group('canView', () {
    test(
      'public league is visible to the owner, another user and anonymous',
      () {
        final l = league(isPublic: true);

        expect(canView(l, owner), isTrue);
        expect(canView(l, other), isTrue);
        expect(canView(l, null), isTrue);
      },
    );

    test('private league is visible to the owner only', () {
      final l = league(isPublic: false);

      expect(canView(l, owner), isTrue);
      expect(canView(l, other), isFalse);
      expect(canView(l, null), isFalse);
    });

    test('an empty viewer id is not the owner', () {
      expect(canView(league(isPublic: false), ''), isFalse);
    });
  });

  group('isOwner', () {
    test('true only for the owner id', () {
      final l = league(isPublic: true);

      expect(isOwner(l, owner), isTrue);
      expect(isOwner(l, other), isFalse);
      expect(isOwner(l, null), isFalse);
    });

    test('public league does not make a non-owner the owner', () {
      expect(isOwner(league(isPublic: true), other), isFalse);
    });
  });
}
