import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/league_member.dart';

/// LeagueMember from the list_league_members row (S122): full name and joined time.
void main() {
  test('fromJson reads the full name and the joined time', () {
    final member = LeagueMember.fromJson({
      'user_id': 'user-1',
      'role': 'admin',
      'full_name': 'Adam',
      'email': null,
      'joined_at': '2026-12-01T10:00:00.000Z',
    });

    expect(member.fullName, 'Adam');
    expect(member.joinedAt, DateTime.utc(2026, 12, 1, 10));
    expect(member.email, isNull);
  });

  test('missing name and time are null, not an error', () {
    final member = LeagueMember.fromJson({
      'user_id': 'user-1',
      'role': 'viewer',
    });

    expect(member.fullName, isNull);
    expect(member.joinedAt, isNull);
  });

  test('toJson round-trips the new fields', () {
    final member = LeagueMember(
      userId: 'user-2',
      role: LeagueRole.viewer,
      fullName: 'Zofia',
      joinedAt: DateTime.utc(2026, 12, 2, 8, 30),
    );

    expect(LeagueMember.fromJson(member.toJson()), member);
  });

  test('equality follows the name and the joined time', () {
    final base = LeagueMember(
      userId: 'u',
      role: LeagueRole.viewer,
      fullName: 'A',
    );

    expect(
      base,
      isNot(LeagueMember(userId: 'u', role: LeagueRole.viewer, fullName: 'B')),
    );
    expect(
      base,
      isNot(
        LeagueMember(
          userId: 'u',
          role: LeagueRole.viewer,
          fullName: 'A',
          joinedAt: DateTime.utc(2026),
        ),
      ),
    );
  });
}
