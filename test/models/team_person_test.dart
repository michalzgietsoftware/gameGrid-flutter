import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/team_person.dart';

Map<String, dynamic> _row() => {
  'id': 'person-1',
  'team_profile_id': 'profile-1',
  'first_name': 'Anna',
  'last_name': 'Kowalska',
  'alias': 'Ania',
  'height_cm': 178,
  'gender': 'female',
  'birth_year': 2012,
  'is_minor': true,
  'roles': ['player', 'captain'],
  'jersey_number': 7,
  'position': 'outside_hitter',
  'public_consent_at': '2026-12-17T09:00:00+00:00',
  'public_consent_by': 'user-1',
  'consent_text_version': 'consent-v1',
  'created_at': '2026-12-16T10:00:00+00:00',
  'updated_at': '2026-12-16T10:00:00+00:00',
};

void main() {
  group('enum wire names', () {
    test('TeamRole uses the SQL labels', () {
      expect(TeamRole.headCoach.wire, 'head_coach');
      expect(TeamRole.teamManager.wire, 'team_manager');
      expect(TeamRole.fromWire('board_member'), TeamRole.boardMember);
    });

    test('VolleyballPosition uses the SQL labels', () {
      expect(VolleyballPosition.middleBlocker.wire, 'middle_blocker');
      expect(
        VolleyballPosition.fromWire('defensive_specialist'),
        VolleyballPosition.defensiveSpecialist,
      );
    });

    test('PersonGender uses the SQL labels', () {
      expect(PersonGender.fromWire('other'), PersonGender.other);
    });

    test('an unknown label throws a FormatException', () {
      expect(() => TeamRole.fromWire('coach'), throwsFormatException);
      expect(() => VolleyballPosition.fromWire('ace'), throwsFormatException);
      expect(() => PersonGender.fromWire('x'), throwsFormatException);
    });

    test('every enum value round-trips through its wire name', () {
      for (final role in TeamRole.values) {
        expect(TeamRole.fromWire(role.wire), role);
      }
      for (final position in VolleyballPosition.values) {
        expect(VolleyballPosition.fromWire(position.wire), position);
      }
      for (final gender in PersonGender.values) {
        expect(PersonGender.fromWire(gender.wire), gender);
      }
    });
  });

  group('TeamPerson', () {
    test('fromJson maps every column', () {
      final person = TeamPerson.fromJson(_row());

      expect(person.firstName, 'Anna');
      expect(person.lastName, 'Kowalska');
      expect(person.alias, 'Ania');
      expect(person.heightCm, 178);
      expect(person.gender, PersonGender.female);
      expect(person.birthYear, 2012);
      expect(person.isMinor, isTrue);
      expect(person.roles, [TeamRole.player, TeamRole.captain]);
      expect(person.jerseyNumber, 7);
      expect(person.position, VolleyballPosition.outsideHitter);
      expect(person.publicConsentAt, DateTime.utc(2026, 12, 17, 9));
      expect(person.publicConsentBy, 'user-1');
      expect(person.consentTextVersion, 'consent-v1');
      expect(person.createdAt, DateTime.utc(2026, 12, 16, 10));
    });

    test(
      'null optional columns map to null and an empty role list is allowed',
      () {
        final person = TeamPerson.fromJson({
          ..._row(),
          'alias': null,
          'height_cm': null,
          'gender': null,
          'birth_year': null,
          'roles': <String>[],
          'jersey_number': null,
          'position': null,
          'public_consent_at': null,
          'public_consent_by': null,
          'consent_text_version': null,
        });

        expect(person.alias, isNull);
        expect(person.gender, isNull);
        expect(person.roles, isEmpty);
        expect(person.position, isNull);
        expect(person.publicConsentAt, isNull);
      },
    );

    test('toJson round-trips through fromJson', () {
      final person = TeamPerson.fromJson(_row());

      expect(TeamPerson.fromJson(person.toJson()), person);
    });

    test('toJson writes the SQL labels', () {
      final json = TeamPerson.fromJson(_row()).toJson();

      expect(json['roles'], ['player', 'captain']);
      expect(json['position'], 'outside_hitter');
      expect(json['gender'], 'female');
    });

    test('equality compares the roles in order', () {
      final a = TeamPerson.fromJson(_row());
      final reordered = TeamPerson.fromJson({
        ..._row(),
        'roles': ['captain', 'player'],
      });

      expect(a == TeamPerson.fromJson(_row()), isTrue);
      expect(a == reordered, isFalse);
    });

    test('toString does not print names', () {
      final text = TeamPerson.fromJson(_row()).toString();

      expect(text, isNot(contains('Anna')));
      expect(text, isNot(contains('Kowalska')));
    });
  });

  group('TeamRole.isStaff (S136)', () {
    test('is false for player and captain only', () {
      final notStaff = {TeamRole.player, TeamRole.captain};

      for (final role in TeamRole.values) {
        expect(role.isStaff, !notStaff.contains(role), reason: role.wire);
      }
    });

    test('is true for every other role', () {
      expect(TeamRole.statistician.isStaff, isTrue);
      expect(TeamRole.headCoach.isStaff, isTrue);
      expect(TeamRole.president.isStaff, isTrue);
    });
  });
}
