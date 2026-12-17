import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/roster_rules.dart';
import 'package:game_grid/models/team_person.dart';

/// A valid, non-captain, non-player person; each test changes one field.
TeamPerson _person({
  String id = 'p1',
  String firstName = 'Anna',
  String lastName = 'Kowalska',
  String? alias,
  int? heightCm,
  int? birthYear,
  bool isMinor = false,
  List<TeamRole> roles = const [TeamRole.headCoach],
  int? jerseyNumber,
  VolleyballPosition? position,
  DateTime? consentAt,
  String? consentVersion,
}) => TeamPerson(
  id: id,
  teamProfileId: 'team-1',
  firstName: firstName,
  lastName: lastName,
  alias: alias,
  heightCm: heightCm,
  birthYear: birthYear,
  isMinor: isMinor,
  roles: roles,
  jerseyNumber: jerseyNumber,
  position: position,
  publicConsentAt: consentAt,
  consentTextVersion: consentVersion,
);

TeamPerson _player({
  String id = 'p1',
  int jerseyNumber = 7,
  VolleyballPosition position = VolleyballPosition.setter,
  List<TeamRole> roles = const [TeamRole.player],
}) => _person(
  id: id,
  roles: roles,
  jerseyNumber: jerseyNumber,
  position: position,
);

Set<RosterRule> _violations(
  TeamPerson p, [
  List<TeamPerson> others = const [],
]) => validatePerson(p, others).violations;

void main() {
  group('validatePerson', () {
    test('a valid staff member passes', () {
      expect(validatePerson(_person(), const []).isValid, isTrue);
    });

    test('a valid player with a jersey, a position and a captain passes', () {
      final captain = _player(roles: const [TeamRole.player, TeamRole.captain]);
      expect(validatePerson(captain, const []).isValid, isTrue);
    });

    test('nameLength: a blank first name fails', () {
      expect(_violations(_person(firstName: '   ')), {RosterRule.nameLength});
    });

    test('nameLength: a last name of 81 characters fails, 80 passes', () {
      expect(_violations(_person(lastName: 'a' * 81)), {RosterRule.nameLength});
      expect(_violations(_person(lastName: 'a' * 80)), isEmpty);
    });

    test('aliasLength: an alias of 41 characters fails', () {
      expect(_violations(_person(alias: 'a' * 41)), {RosterRule.aliasLength});
    });

    test('birthYearRange: 1899 fails, 1900 passes', () {
      expect(_violations(_person(birthYear: 1899)), {
        RosterRule.birthYearRange,
      });
      expect(_violations(_person(birthYear: 1900)), isEmpty);
    });

    test('heightRange: 99 cm fails, 100 cm passes, 251 cm fails', () {
      expect(_violations(_person(heightCm: 99)), {RosterRule.heightRange});
      expect(_violations(_person(heightCm: 100)), isEmpty);
      expect(_violations(_person(heightCm: 251)), {RosterRule.heightRange});
    });

    test('rolesRequired: no role fails', () {
      expect(_violations(_person(roles: const [])), {RosterRule.rolesRequired});
    });

    test('rolesDistinct: a role twice fails', () {
      expect(
        _violations(_person(roles: const [TeamRole.doctor, TeamRole.doctor])),
        {RosterRule.rolesDistinct},
      );
    });

    test('playerFields: player without jersey and position fails', () {
      expect(_violations(_person(roles: const [TeamRole.player])), {
        RosterRule.playerFields,
      });
    });

    test('playerFields: a jersey without player fails', () {
      expect(_violations(_person(jerseyNumber: 4)), {RosterRule.playerFields});
    });

    test('playerFields: a jersey without a position fails', () {
      expect(
        _violations(_person(roles: const [TeamRole.player], jerseyNumber: 7)),
        {RosterRule.playerFields},
      );
    });

    test('captainNeedsPlayer: a captain who is not a player fails', () {
      expect(_violations(_person(roles: const [TeamRole.captain])), {
        RosterRule.captainNeedsPlayer,
      });
    });

    test('jerseyRange: 100 fails, 99 passes', () {
      expect(_violations(_player(jerseyNumber: 100)), {RosterRule.jerseyRange});
      expect(_violations(_player(jerseyNumber: 99)), isEmpty);
    });

    test('jerseyTaken: a number another person has fails, the same number on the person itself passes', () {
      final other = _player(id: 'p2', jerseyNumber: 7);
      expect(_violations(_player(id: 'p1', jerseyNumber: 7), [other]), {
        RosterRule.jerseyTaken,
      });
      // the caller leaves the person out of others, so an edit of the same row is not a clash
      expect(_violations(_player(jerseyNumber: 7), const []), isEmpty);
    });

    test('captainTaken: a second captain fails', () {
      final captain = _player(
        id: 'p2',
        jerseyNumber: 9,
        roles: const [TeamRole.player, TeamRole.captain],
      );
      expect(
        _violations(
          _player(
            id: 'p1',
            jerseyNumber: 10,
            roles: const [TeamRole.player, TeamRole.captain],
          ),
          [captain],
        ),
        {RosterRule.captainTaken},
      );
    });

    test('consentFields: consent time without text version fails, and the reverse too', () {
      expect(_violations(_person(consentAt: DateTime.utc(2026, 12, 17))), {
        RosterRule.consentFields,
      });
      expect(_violations(_person(consentVersion: 'consent-v1')), {
        RosterRule.consentFields,
      });
      expect(
        _violations(
          _person(
            consentAt: DateTime.utc(2026, 12, 17),
            consentVersion: 'consent-v1',
          ),
        ),
        isEmpty,
      );
    });
  });

  group('name length follows the database (btrim of spaces, code points)', () {
    test('a tab-only first name is kept by btrim, so it is one character and passes', () {
      expect(_violations(_person(firstName: '\t')), isEmpty);
    });

    test('a name of spaces only fails', () {
      expect(_violations(_person(firstName: '   ')), {RosterRule.nameLength});
    });

    test('60 emoji (120 UTF-16 units) pass as first name, 61 fail', () {
      expect(_violations(_person(firstName: '\u{1F3D0}' * 60)), isEmpty);
      expect(_violations(_person(firstName: '\u{1F3D0}' * 61)), {
        RosterRule.nameLength,
      });
    });

    test('80 emoji pass as last name, 81 fail', () {
      expect(_violations(_person(lastName: '\u{1F3D0}' * 80)), isEmpty);
      expect(_violations(_person(lastName: '\u{1F3D0}' * 81)), {
        RosterRule.nameLength,
      });
    });

    test('40 emoji pass as alias, 41 fail; a tab-only alias passes', () {
      expect(_violations(_person(alias: '\u{1F3D0}' * 40)), isEmpty);
      expect(_violations(_person(alias: '\u{1F3D0}' * 41)), {
        RosterRule.aliasLength,
      });
      expect(_violations(_person(alias: '\t')), isEmpty);
    });

    test('spaces around the name are not counted', () {
      expect(_violations(_person(lastName: '  ${'a' * 80}  ')), isEmpty);
    });
  });

  group('isMinor', () {
    test('the checkbox alone makes a minor, whatever the age', () {
      expect(
        isMinor(_person(isMinor: true), threshold: 15, currentYear: 2026),
        isTrue,
      );
    });

    test('a birth year at or below the threshold is a minor', () {
      // 2026 - 2011 = 15 <= 15
      expect(
        isMinor(_person(birthYear: 2011), threshold: 15, currentYear: 2026),
        isTrue,
      );
    });

    test('a birth year one year older than the threshold is not a minor', () {
      // 2026 - 2010 = 16 > 15
      expect(
        isMinor(_person(birthYear: 2010), threshold: 15, currentYear: 2026),
        isFalse,
      );
    });

    test('no checkbox and no birth year is not a minor', () {
      expect(isMinor(_person(), threshold: 15, currentYear: 2026), isFalse);
    });
  });
}
