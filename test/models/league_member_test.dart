import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/league_member.dart';

void main() {
  group('LeagueRole', () {
    test('parses the database values', () {
      expect(LeagueRole.fromJson('owner'), LeagueRole.owner);
      expect(LeagueRole.fromJson('admin'), LeagueRole.admin);
      expect(LeagueRole.fromJson('viewer'), LeagueRole.viewer);
    });

    test('serialises to the database value', () {
      expect(LeagueRole.owner.toJson(), 'owner');
      expect(LeagueRole.admin.toJson(), 'admin');
      expect(LeagueRole.viewer.toJson(), 'viewer');
    });

    test('referee and differently cased values throw, no fallback', () {
      expect(
        () => LeagueRole.fromJson('referee'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => LeagueRole.fromJson('Owner'),
        throwsA(isA<FormatException>()),
      );
      expect(() => LeagueRole.fromJson(''), throwsA(isA<FormatException>()));
    });
  });

  group('LeagueMember', () {
    test('fromJson maps user_id and role, email null when absent', () {
      final member = LeagueMember.fromJson({
        'user_id': 'user-1',
        'role': 'admin',
      });

      expect(member.userId, 'user-1');
      expect(member.role, LeagueRole.admin);
      expect(member.email, isNull);
    });

    test('fromJson reads an email when the row carries one', () {
      final member = LeagueMember.fromJson({
        'user_id': 'user-1',
        'role': 'owner',
        'email': 'owner@example.test',
      });

      expect(member.email, 'owner@example.test');
    });

    test('fromJson with an unknown role throws', () {
      expect(
        () => LeagueMember.fromJson({'user_id': 'user-1', 'role': 'referee'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('toJson round-trips through fromJson', () {
      const member = LeagueMember(
        userId: 'user-2',
        role: LeagueRole.viewer,
        email: 'viewer@example.test',
      );

      expect(LeagueMember.fromJson(member.toJson()), member);
    });

    test('equality and hashCode follow user, role and email', () {
      const a = LeagueMember(userId: 'user-1', role: LeagueRole.owner);
      const same = LeagueMember(userId: 'user-1', role: LeagueRole.owner);
      const otherRole = LeagueMember(userId: 'user-1', role: LeagueRole.admin);
      const withEmail = LeagueMember(
        userId: 'user-1',
        role: LeagueRole.owner,
        email: 'x@example.test',
      );

      expect(a, same);
      expect(a.hashCode, same.hashCode);
      expect(a, isNot(otherRole));
      expect(a, isNot(withEmail));
    });

    test('toString leaves out the email', () {
      const member = LeagueMember(
        userId: 'user-1',
        role: LeagueRole.owner,
        email: 'private@example.test',
      );

      expect(member.toString(), 'LeagueMember(user-1, owner)');
      expect(member.toString(), isNot(contains('private@example.test')));
    });
  });
}
