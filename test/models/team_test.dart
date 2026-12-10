import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/team.dart';

Map<String, dynamic> _row({String? logoUrl = 'https://cdn.example/logo.png'}) =>
    {
      'id': 'team-1',
      'league_id': 'league-1',
      'name': 'Blue Foxes',
      'logo_url': logoUrl,
      'created_at': '2026-12-06T10:00:00.123456+00:00',
      'updated_at': '2026-12-07T09:30:00+00:00',
    };

void main() {
  group('Team.fromJson', () {
    test('maps the columns and ignores the audit timestamps', () {
      final team = Team.fromJson(_row());

      expect(team.id, 'team-1');
      expect(team.leagueId, 'league-1');
      expect(team.name, 'Blue Foxes');
      expect(team.logoUrl, 'https://cdn.example/logo.png');
    });

    test('a null logo_url gives a null logoUrl', () {
      expect(Team.fromJson(_row(logoUrl: null)).logoUrl, isNull);
    });

    test('a row without logo_url at all is tolerated', () {
      final row = _row()..remove('logo_url');

      expect(Team.fromJson(row).logoUrl, isNull);
    });
  });

  group('Team.toJson', () {
    test('writes the snake_case columns, with null logo kept as null', () {
      const team = Team(id: 'team-1', leagueId: 'league-1', name: 'Blue Foxes');

      expect(team.toJson(), {
        'id': 'team-1',
        'league_id': 'league-1',
        'name': 'Blue Foxes',
        'logo_url': null,
      });
    });

    test('round-trips through fromJson', () {
      final team = Team.fromJson(_row());

      expect(Team.fromJson(team.toJson()), team);
    });
  });

  test('equal fields are equal, and a different logo is not', () {
    final a = Team.fromJson(_row());
    final b = Team.fromJson(_row());
    final c = Team.fromJson(_row(logoUrl: null));

    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a == c, isFalse);
  });
}
