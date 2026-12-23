import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_error_matchers.dart';

import 'package:game_grid/controllers/staff_link_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/consent_texts.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/staff_link.dart';
import 'package:game_grid/models/team_person.dart';

import '../fakes/fake_team_roster_service.dart';

const _teamId = 'team-1';

TeamPerson _staff(String id, {bool linked = false}) => TeamPerson(
  id: id,
  teamProfileId: _teamId,
  firstName: 'Ola',
  lastName: 'Nowak',
  roles: const [TeamRole.statistician],
  isAccountLinked: linked,
);

void main() {
  late FakeTeamRosterService roster;
  late StaffLinkController controller;

  setUp(() {
    roster = FakeTeamRosterService(people: [_staff('person-1')]);
    controller = StaffLinkController(roster);
  });

  tearDown(() => controller.dispose());

  group('linkSelf ("This is me")', () {
    test(
      'without the declaration nothing is sent and the result is Validation',
      () async {
        final result = await controller.linkSelf(
          'person-1',
          declarationAccepted: false,
        );

        expect(result, isA<Err<void>>());
        expect(roster.recorder.countOf('linkSelf'), 0);
        expect(controller.error, isA<Validation>());
      },
    );

    test(
      'with the declaration it sends the current declaration version',
      () async {
        final result = await controller.linkSelf(
          'person-1',
          declarationAccepted: true,
        );

        expect(result, isA<Ok<void>>());
        final call = roster.recorder.calls.single;
        expect(call.method, 'linkSelf');
        expect(call.args, ['person-1', StatisticianDeclaration.version]);
        expect(controller.error, isNull);
        expect(controller.busy, isFalse);
      },
    );

    test('a refusal is kept as the error', () async {
      roster.linkSelfError = const Conflict(ConflictKind.staffAlreadyLinked);

      await controller.linkSelf('person-1', declarationAccepted: true);

      expect(controller.error, isConflict(ConflictKind.staffAlreadyLinked));
    });
  });

  group('createLink (invite)', () {
    test('keeps the link of the call until it is cleared', () async {
      final result = await controller.createLink('person-1');

      expect(result, isA<Ok<ClaimLink>>());
      expect(controller.link?.token, roster.createdToken);
      controller.clearLink();
      expect(controller.link, isNull);
    });

    test('a failed call keeps no link and keeps the error', () async {
      roster.createLinkError = const Forbidden();

      final result = await controller.createLink('person-1');

      expect(result, isA<Err<ClaimLink>>());
      expect(controller.link, isNull);
      expect(controller.error, isA<Forbidden>());
    });

    test('the link text never shows the token', () async {
      await controller.createLink('person-1');

      expect(controller.link.toString(), isNot(contains(roster.createdToken)));
    });
  });

  test('notifies listeners while busy and after the call', () async {
    final states = <bool>[];
    controller.addListener(() => states.add(controller.busy));

    await controller.createLink('person-1');

    expect(states, [true, false]);
  });
}
