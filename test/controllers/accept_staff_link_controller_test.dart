import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_error_matchers.dart';

import 'package:game_grid/controllers/accept_staff_link_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/consent_texts.dart';
import 'package:game_grid/domain/result.dart';

import '../fakes/fake_team_roster_service.dart';

void main() {
  late FakeTeamRosterService roster;
  late AcceptStaffLinkController controller;

  setUp(() {
    roster = FakeTeamRosterService();
    controller = AcceptStaffLinkController(roster.claimToken, roster);
  });

  tearDown(() => controller.dispose());

  test('without the declaration nothing is sent', () async {
    final result = await controller.accept(declarationAccepted: false);

    expect(result, isA<Err<String>>());
    expect(roster.recorder.countOf('claimStaffLink'), 0);
    expect(controller.tokenSpent, isFalse);
  });

  test('accepted with the declaration: sends the token and the version, sets the team', () async {
    final result = await controller.accept(declarationAccepted: true);

    expect(result, isOk<String>('Aces'));
    expect(controller.teamName, 'Aces');
    expect(controller.tokenSpent, isTrue);
    final call = roster.recorder.calls.single;
    expect(call.args, [roster.claimToken, StatisticianDeclaration.version]);
  });

  test('a second accept after success sends nothing more', () async {
    await controller.accept(declarationAccepted: true);
    final again = await controller.accept(declarationAccepted: true);

    expect(again, isOk<String>('Aces'));
    expect(roster.recorder.countOf('claimStaffLink'), 1);
  });

  test(
    'an invalid token is Conflict(claimInvalid) and spends the token',
    () async {
      final wrong = AcceptStaffLinkController('not-the-token-0000000', roster);
      addTearDown(wrong.dispose);

      await wrong.accept(declarationAccepted: true);

      expect(wrong.error, isConflict(ConflictKind.claimInvalid));
      expect(wrong.tokenSpent, isTrue);
      expect(wrong.teamName, isNull);
    },
  );

  test('the rate limit keeps the token: the invitee may retry later', () async {
    roster.claimError = const Conflict(ConflictKind.claimRateLimited);

    await controller.accept(declarationAccepted: true);

    expect(controller.error, isConflict(ConflictKind.claimRateLimited));
    expect(controller.tokenSpent, isFalse);
  });

  test(
    'a network failure keeps the token so that Retry can send it again',
    () async {
      roster.claimError = const Network();

      await controller.accept(declarationAccepted: true);
      expect(controller.error, isA<Network>());
      expect(controller.tokenSpent, isFalse);

      roster.claimError = null;
      final retry = await controller.accept(declarationAccepted: true);

      expect(retry, isOk<String>('Aces'));
      expect(roster.recorder.countOf('claimStaffLink'), 2);
    },
  );

  test('peek reads the team of the token and claims nothing', () async {
    await controller.peek();

    expect(controller.team, 'Aces');
    expect(controller.tokenSpent, isFalse);
    expect(roster.recorder.countOf('peekStaffLink'), 1);
    expect(roster.recorder.countOf('claimStaffLink'), 0);
  });

  test('peek runs once', () async {
    await controller.peek();
    await controller.peek();

    expect(roster.recorder.countOf('peekStaffLink'), 1);
  });

  test('an invalid token refused by the preview spends the token', () async {
    final wrong = AcceptStaffLinkController('not-the-token-0000000', roster);
    addTearDown(wrong.dispose);

    await wrong.peek();

    expect(wrong.team, isNull);
    expect(wrong.error, isA<Conflict>());
    expect(wrong.tokenSpent, isTrue);
  });

  test('the rate limit on the preview keeps the token', () async {
    roster.peekError = const Conflict(ConflictKind.claimRateLimited);

    await controller.peek();

    expect(controller.error, const Conflict(ConflictKind.claimRateLimited));
    expect(controller.tokenSpent, isFalse);
  });
}
