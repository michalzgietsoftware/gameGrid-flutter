import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/league_member.dart';

Map<String, dynamic> _row({Object? members, bool withMembersKey = true}) => {
  'id': 'league-1',
  'user_id': 'user-1',
  'name': 'Monday Cup',
  'season_name': '2026/27',
  'status': 'PLANNED',
  'start_date': '2027-01-10T18:00:00+00:00',
  'finished_at': null,
  'archived_at': null,
  'is_public': true,
  'created_at': '2026-12-06T10:00:00+00:00',
  'updated_at': '2026-12-06T10:00:00+00:00',
  'version': 1,
  if (withMembersKey) 'league_members': members,
};

void main() {
  group('League.myRole (S58)', () {
    test('is null when the query embeds no membership', () {
      expect(League.fromJson(_row(withMembersKey: false)).myRole, isNull);
    });

    test('is null for an empty membership list (not a member)', () {
      expect(League.fromJson(_row(members: <Object>[])).myRole, isNull);
    });

    test('reads the role of the embedded row (list form)', () {
      final league = League.fromJson(
        _row(
          members: [
            {'role': 'admin'},
          ],
        ),
      );

      expect(league.myRole, LeagueRole.admin);
    });

    test('reads the role of an embedded row (single map form)', () {
      final league = League.fromJson(_row(members: {'role': 'viewer'}));

      expect(league.myRole, LeagueRole.viewer);
    });

    test('an unknown embedded role throws, no fallback', () {
      expect(
        () => League.fromJson(_row(members: {'role': 'referee'})),
        throwsA(isA<FormatException>()),
      );
    });

    test('toJson does not write myRole (not a column)', () {
      final league = League.fromJson(_row(members: {'role': 'owner'}));

      expect(league.myRole, LeagueRole.owner);
      expect(league.toJson().containsKey('league_members'), isFalse);
      expect(league.toJson().containsKey('myRole'), isFalse);
    });

    test('copyWith sets and keeps myRole', () {
      final league = League.fromJson(_row());

      expect(
        league.copyWith(myRole: LeagueRole.admin).myRole,
        LeagueRole.admin,
      );
      expect(
        league.copyWith(myRole: LeagueRole.admin).copyWith().myRole,
        LeagueRole.admin,
      );
    });

    test('equality includes myRole', () {
      final base = League.fromJson(_row());
      final owner = base.copyWith(myRole: LeagueRole.owner);

      expect(owner, isNot(base));
      expect(owner, owner.copyWith());
      expect(owner.hashCode, owner.copyWith().hashCode);
    });
  });
}
