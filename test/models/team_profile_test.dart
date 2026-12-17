import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/team_profile.dart';

void main() {
  final row = <String, dynamic>{
    'id': 'profile-1',
    'name': 'Blue Foxes',
    'city': 'Kraków',
    'description': 'Friday league side',
    'logo_url': null,
    'is_public': true,
    'my_role': 'manager',
  };

  test('fromJson maps the snake_case columns and the role', () {
    final team = TeamProfile.fromJson(row);

    expect(team.id, 'profile-1');
    expect(team.name, 'Blue Foxes');
    expect(team.city, 'Kraków');
    expect(team.description, 'Friday league side');
    expect(team.logoUrl, isNull);
    expect(team.isPublic, isTrue);
    expect(team.myRole, TeamManagerRole.manager);
  });

  test('a missing my_role and null optional columns are tolerated', () {
    final team = TeamProfile.fromJson({
      'id': 'profile-2',
      'name': 'Aces',
      'city': null,
      'description': null,
      'logo_url': null,
      'is_public': false,
    });

    expect(team.city, isNull);
    expect(team.myRole, isNull);
    expect(team.isPublic, isFalse);
  });

  test('toJson round-trips through fromJson', () {
    final team = TeamProfile.fromJson(row);

    expect(TeamProfile.fromJson(team.toJson()), team);
    expect(team.toJson()['my_role'], 'manager');
  });

  test('the owner role is written with its SQL label', () {
    expect(TeamManagerRole.owner.wire, 'owner');
    expect(
      TeamProfile.fromJson({...row, 'my_role': 'owner'}).myRole,
      TeamManagerRole.owner,
    );
  });

  test('an unknown role label throws', () {
    expect(
      () => TeamProfile.fromJson({...row, 'my_role': 'viewer'}),
      throwsFormatException,
    );
  });

  test('equality compares every field', () {
    final a = TeamProfile.fromJson(row);
    final b = TeamProfile.fromJson({...row, 'is_public': false});

    expect(a == TeamProfile.fromJson(row), isTrue);
    expect(a == b, isFalse);
  });

  test('toString does not print the name', () {
    expect(TeamProfile.fromJson(row).toString(), isNot(contains('Blue Foxes')));
  });
}
