import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/accept_invitation_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/invitation_acceptance.dart';
import 'package:game_grid/models/league_member.dart';

import '../fakes/fake_invitation_accept_service.dart';

void main() {
  const accepted = InvitationAcceptance(
    leagueId: 'league-9',
    role: LeagueRole.admin,
  );

  group('AcceptInvitationController', () {
    test('a link with a token sends it once and records the league', () async {
      final service = FakeInvitationAcceptService(result: const Ok(accepted));
      final controller = AcceptInvitationController(service, token: 'tok');

      await controller.accept();

      expect(service.tokens, ['tok']);
      expect(controller.acceptedLeagueId, 'league-9');
      expect(controller.outcome, isNull);
      expect(controller.error, isNull);
      expect(controller.canAccept, isFalse);
    });

    test(
      'no token is the result route: invalid, and no call is made',
      () async {
        final service = FakeInvitationAcceptService();
        final controller = AcceptInvitationController(service);

        await controller.accept();

        expect(controller.outcome, InvitationOutcome.invalid);
        expect(service.tokens, isEmpty);
        expect(controller.canAccept, isFalse);
      },
    );

    test('an initial outcome is shown without a call', () async {
      final service = FakeInvitationAcceptService();
      final controller = AcceptInvitationController(
        service,
        initialOutcome: InvitationOutcome.expired,
      );

      await controller.accept();

      expect(controller.outcome, InvitationOutcome.expired);
      expect(service.tokens, isEmpty);
    });

    final refusals = <ConflictKind, InvitationOutcome>{
      ConflictKind.invitationInvalid: InvitationOutcome.invalid,
      ConflictKind.invitationRevoked: InvitationOutcome.revoked,
      ConflictKind.invitationAlreadyAccepted: InvitationOutcome.alreadyAccepted,
      ConflictKind.invitationExpired: InvitationOutcome.expired,
      ConflictKind.invitationEmailMismatch: InvitationOutcome.emailMismatch,
    };
    for (final entry in refusals.entries) {
      test('${entry.key.name} is the ${entry.value.name} outcome and the '
          'token is dropped', () async {
        final service = FakeInvitationAcceptService(
          result: Err(Conflict(entry.key)),
        );
        final controller = AcceptInvitationController(service, token: 'tok');

        await controller.accept();

        expect(controller.outcome, entry.value);
        expect(controller.error, isNull);
        expect(controller.canAccept, isFalse);
        // A decided refusal is not sent again.
        await controller.accept();
        expect(service.tokens, ['tok']);
      });
    }

    test(
      'a network failure keeps the token so that retry sends it again',
      () async {
        final service = FakeInvitationAcceptService(
          result: const Err(Network()),
        );
        final controller = AcceptInvitationController(service, token: 'tok');

        await controller.accept();

        expect(controller.error, isA<Network>());
        expect(controller.outcome, isNull);
        expect(controller.canAccept, isTrue);

        service.result = const Ok(accepted);
        await controller.accept();

        expect(service.tokens, ['tok', 'tok']);
        expect(controller.acceptedLeagueId, 'league-9');
        expect(controller.error, isNull);
      },
    );

    test('a signed-out failure is an error, not a refusal', () async {
      final service = FakeInvitationAcceptService(
        result: const Err(Unauthenticated()),
      );
      final controller = AcceptInvitationController(service, token: 'tok');

      await controller.accept();

      expect(controller.error, isA<Unauthenticated>());
      expect(controller.outcome, isNull);
    });

    test('a call while one is in flight makes no second request', () async {
      final service = FakeInvitationAcceptService(result: const Ok(accepted));
      final controller = AcceptInvitationController(service, token: 'tok');

      final first = controller.accept();
      final second = controller.accept();
      await Future.wait([first, second]);

      expect(service.tokens, ['tok']);
    });

    test('notifies while in flight and after the result', () async {
      final service = FakeInvitationAcceptService(result: const Ok(accepted));
      final controller = AcceptInvitationController(service, token: 'tok');
      var notifications = 0;
      controller.addListener(() => notifications++);

      await controller.accept();

      // In flight, then the result.
      expect(notifications, 2);
    });

    test(
      'dispose during the call drops the late result without throwing',
      () async {
        final service = FakeInvitationAcceptService(result: const Ok(accepted));
        final controller = AcceptInvitationController(service, token: 'tok');

        final pending = controller.accept();
        controller.dispose();

        await expectLater(pending, completes);
      },
    );
  });
}
