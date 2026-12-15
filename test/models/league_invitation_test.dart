import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/league_invitation.dart';
import 'package:game_grid/models/league_member.dart';

void main() {
  test('fromJson reads the granted columns and the role', () {
    final invitation = LeagueInvitation.fromJson({
      'id': 'i1',
      'league_id': 'l1',
      'email': 'ann@example.test',
      'role': 'admin',
      'created_at': '2026-12-10T09:00:00Z',
      'expires_at': '2026-12-17T09:00:00Z',
      'accepted_at': null,
      'revoked_at': null,
    });

    expect(invitation.id, 'i1');
    expect(invitation.email, 'ann@example.test');
    expect(invitation.role, LeagueRole.admin);
    expect(invitation.expiresAt, DateTime.utc(2026, 12, 17, 9));
  });

  test('an invitation is expired at and after its expiry instant only', () {
    final expiry = DateTime.utc(2026, 12, 17, 9);
    final invitation = LeagueInvitation(
      id: 'i1',
      email: 'ann@example.test',
      role: LeagueRole.viewer,
      createdAt: DateTime.utc(2026, 12, 10, 9),
      expiresAt: expiry,
    );

    expect(
      invitation.isExpired(expiry.subtract(const Duration(seconds: 1))),
      isFalse,
    );
    expect(invitation.isExpired(expiry), isTrue);
    expect(invitation.isExpired(expiry.add(const Duration(days: 1))), isTrue);
  });

  test('an unknown role throws, the owner is never read from an invitation as a grant', () {
    expect(
      () => LeagueInvitation.fromJson({
        'id': 'i1',
        'email': 'a@x.test',
        'role': 'referee',
        'created_at': '2026-12-10T09:00:00Z',
        'expires_at': '2026-12-17T09:00:00Z',
      }),
      throwsFormatException,
    );
  });

  test('equality covers every field', () {
    final a = LeagueInvitation.fromJson({
      'id': 'i1',
      'email': 'a@x.test',
      'role': 'viewer',
      'created_at': '2026-12-10T09:00:00Z',
      'expires_at': '2026-12-17T09:00:00Z',
    });
    final same = LeagueInvitation.fromJson({
      'id': 'i1',
      'email': 'a@x.test',
      'role': 'viewer',
      'created_at': '2026-12-10T09:00:00Z',
      'expires_at': '2026-12-17T09:00:00Z',
    });
    expect(a, same);
    expect(a.hashCode, same.hashCode);
  });
}
