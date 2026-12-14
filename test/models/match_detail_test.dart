import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/match_detail.dart';

Map<String, dynamic> _leagueJson({
  Object? archivedAt,
  bool omitArchivedAt = false,
}) => {
  'id': 'l-1',
  'name': 'Friday League',
  'season_name': '2026/27',
  'user_id': 'u-1',
  'is_public': true,
  if (!omitArchivedAt) 'archived_at': archivedAt,
};

void main() {
  group('LeagueInfo.fromJson', () {
    test('reads the embedded league columns', () {
      final league = LeagueInfo.fromJson(_leagueJson());

      expect(league.id, 'l-1');
      expect(league.name, 'Friday League');
      expect(league.seasonName, '2026/27');
      expect(league.ownerId, 'u-1');
      expect(league.isPublic, isTrue);
      expect(league.archivedAt, isNull);
      expect(league.isArchived, isFalse);
    });

    test('a null archived_at is an active league', () {
      final league = LeagueInfo.fromJson(_leagueJson(archivedAt: null));

      expect(league.archivedAt, isNull);
      expect(league.isArchived, isFalse);
    });

    test('a missing archived_at is an active league', () {
      final league = LeagueInfo.fromJson(_leagueJson(omitArchivedAt: true));

      expect(league.archivedAt, isNull);
      expect(league.isArchived, isFalse);
    });

    test('a timestamp archived_at parses to an archived league', () {
      final league = LeagueInfo.fromJson(
        _leagueJson(archivedAt: '2026-12-01T09:30:00+00:00'),
      );

      expect(league.archivedAt, DateTime.utc(2026, 12, 1, 9, 30));
      expect(league.isArchived, isTrue);
    });
  });
}
