import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/team_link_request.dart';

Map<String, dynamic> _row({Object? teams, Object? profile}) => {
  'id': 'r1',
  'team_id': 'team-1',
  'team_profile_id': 'p1',
  'status': 'pending',
  'created_at': '2026-12-16T09:00:00Z',
  'teams':
      teams ??
      {
        'name': 'Aces',
        'leagues': {
          'name': 'Summer Cup',
          'season_name': '2027',
          'is_public': false,
        },
      },
  'team_profiles': profile ?? {'name': 'Blue Foxes'},
};

void main() {
  group('TeamLinkStatus', () {
    test('wire names are the SQL labels', () {
      expect(TeamLinkStatus.pending.wire, 'pending');
      expect(TeamLinkStatus.accepted.wire, 'accepted');
      expect(TeamLinkStatus.declined.wire, 'declined');
      expect(TeamLinkStatus.revoked.wire, 'revoked');
      expect(TeamLinkStatus.fromWire('revoked'), TeamLinkStatus.revoked);
    });

    test('an unknown label throws', () {
      expect(() => TeamLinkStatus.fromWire('archived'), throwsFormatException);
    });
  });

  group('TeamLinkRequest.fromJson', () {
    test('maps the columns and the embedded names', () {
      final request = TeamLinkRequest.fromJson(_row());

      expect(request.id, 'r1');
      expect(request.teamId, 'team-1');
      expect(request.teamProfileId, 'p1');
      expect(request.status, TeamLinkStatus.pending);
      expect(request.createdAt, DateTime.utc(2026, 12, 16, 9));
      expect(request.teamName, 'Aces');
      expect(request.profileName, 'Blue Foxes');
      expect(request.leagueName, 'Summer Cup');
      expect(request.season, '2027');
      expect(request.leagueIsPublic, isFalse);
    });

    test('a hidden league (null embed) leaves the league fields null', () {
      final request = TeamLinkRequest.fromJson(
        _row(teams: {'name': 'Aces', 'leagues': null}),
      );

      expect(request.teamName, 'Aces');
      expect(request.leagueName, isNull);
      expect(request.season, isNull);
      expect(request.leagueIsPublic, isNull);
    });

    test('a missing teams and profile embed leaves the names null', () {
      final row = _row()
        ..remove('teams')
        ..remove('team_profiles');

      final request = TeamLinkRequest.fromJson(row);

      expect(request.teamName, isNull);
      expect(request.profileName, isNull);
      expect(request.leagueName, isNull);
    });

    test('an embed sent as a list is read as its first element', () {
      final request = TeamLinkRequest.fromJson(
        _row(
          profile: [
            {'name': 'Blue Foxes'},
          ],
        ),
      );

      expect(request.profileName, 'Blue Foxes');
    });

    test('a null created_at is tolerated', () {
      final row = _row()..['created_at'] = null;

      expect(TeamLinkRequest.fromJson(row).createdAt, isNull);
    });

    test('an unknown status throws', () {
      final row = _row()..['status'] = 'archived';

      expect(() => TeamLinkRequest.fromJson(row), throwsFormatException);
    });
  });

  group('TeamLinkRequest equality and output', () {
    test('equal fields are equal, a different status is not', () {
      final a = TeamLinkRequest.fromJson(_row());
      final b = TeamLinkRequest.fromJson(_row());
      final c = TeamLinkRequest.fromJson(_row()..['status'] = 'revoked');

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == c, isFalse);
    });

    test('toJson writes the flat columns only', () {
      final request = TeamLinkRequest.fromJson(_row());

      expect(request.toJson(), {
        'id': 'r1',
        'team_id': 'team-1',
        'team_profile_id': 'p1',
        'status': 'pending',
        'created_at': '2026-12-16T09:00:00.000Z',
      });
    });

    test('toString has the id and status, not the names', () {
      final text = TeamLinkRequest.fromJson(_row()).toString();

      expect(text, 'TeamLinkRequest(r1, pending)');
      expect(text.contains('Aces'), isFalse);
    });
  });
}
