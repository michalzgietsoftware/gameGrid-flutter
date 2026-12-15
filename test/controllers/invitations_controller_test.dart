import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/invitations_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league_invitation.dart';
import 'package:game_grid/models/league_member.dart';

import '../fakes/fake_invitation_service.dart';

const _league = 'l1';

LeagueInvitation _invitation(String id, String email, {DateTime? created}) {
  // Created now, so the seven-day window is open for the fake's duplicate check (real clock).
  final at = created ?? DateTime.now();
  return LeagueInvitation(
    id: id,
    email: email,
    role: LeagueRole.viewer,
    createdAt: at,
    expiresAt: at.add(const Duration(days: 7)),
  );
}

/// An invite call that stays in flight until the test completes [gate].
class _GatedInvite extends FakeInvitationService {
  final gate = Completer<Result<void>>();

  @override
  Future<Result<void>> invite(String leagueId, String email, LeagueRole role) {
    recorder.record('invite', [leagueId, email, role]);
    return gate.future;
  }
}

void main() {
  test('load shows loading, then the pending list newest first', () async {
    final service = FakeInvitationService(
      invitations: [_invitation('a', 'a@x.test'), _invitation('b', 'b@x.test')],
    );
    final controller = InvitationsController(service, _league);
    final states = <ViewState>[];
    controller.addListener(() => states.add(controller.state));

    await controller.load();

    expect(controller.state, ViewState.ready);
    expect(controller.invitations.map((i) => i.id), ['b', 'a']);
    expect(states, contains(ViewState.loading));
    expect(service.recorder.countOf('listPending'), 1);
  });

  test('load error is kept and a retry loads', () async {
    final service = FakeInvitationService()..listError = const Network();
    final controller = InvitationsController(service, _league);

    await controller.load();
    expect(controller.state, ViewState.error);
    expect(controller.error, isA<Network>());

    service.listError = null;
    await controller.load();
    expect(controller.state, ViewState.ready);
    expect(controller.error, isNull);
  });

  test(
    'invite trims the address, sends the role and reloads on success',
    () async {
      final service = FakeInvitationService();
      final controller = InvitationsController(service, _league);
      await controller.load();

      final result = await controller.invite(
        '  New@Example.test ',
        LeagueRole.admin,
      );

      expect(result, isA<Ok<void>>());
      final invite = service.recorder.calls.singleWhere(
        (c) => c.method == 'invite',
      );
      expect(invite.args, [_league, 'New@Example.test', LeagueRole.admin]);
      expect(controller.invitations.single.email, 'new@example.test');
      expect(service.recorder.countOf('listPending'), 2);
    },
  );

  test('a refused invite returns its error and keeps the list', () async {
    final service = FakeInvitationService(
      invitations: [_invitation('a', 'a@x.test')],
    );
    final controller = InvitationsController(service, _league);
    await controller.load();

    final result = await controller.invite('a@x.test', LeagueRole.viewer);

    expect(result, isA<Err<void>>());
    expect(
      (result as Err<void>).error,
      const Conflict(ConflictKind.invitationDuplicatePending),
    );
    expect(controller.invitations.map((i) => i.id), ['a']);
    expect(controller.isInviting, isFalse);
    expect(
      service.recorder.countOf('listPending'),
      1,
      reason: 'no reload after a refusal',
    );
  });

  test('a second invite while one is in flight makes no call', () async {
    final service = _GatedInvite();
    final controller = InvitationsController(service, _league);

    final first = controller.invite('a@x.test', LeagueRole.viewer);
    expect(controller.isInviting, isTrue);
    final second = await controller.invite('b@x.test', LeagueRole.viewer);

    expect(
      (second as Err<void>).error,
      const Conflict(ConflictKind.businessRuleViolation),
    );
    expect(service.recorder.countOf('invite'), 1);
    service.gate.complete(const Ok<void>(null));
    await first;
    expect(controller.isInviting, isFalse);
  });

  test('revoke removes the invitation and reloads', () async {
    final service = FakeInvitationService(
      invitations: [_invitation('a', 'a@x.test'), _invitation('b', 'b@x.test')],
    );
    final controller = InvitationsController(service, _league);
    await controller.load();

    final result = await controller.revoke('a');

    expect(result, isA<Ok<void>>());
    expect(controller.invitations.map((i) => i.id), ['b']);
    expect(controller.isBusy('a'), isFalse);
  });

  test(
    'a revoke of an unknown invitation is NotFound and keeps the list',
    () async {
      final service = FakeInvitationService(
        invitations: [_invitation('a', 'a@x.test')],
      );
      final controller = InvitationsController(service, _league);
      await controller.load();

      final result = await controller.revoke('zz');

      expect((result as Err<void>).error, isA<NotFound>());
      expect(controller.invitations.map((i) => i.id), ['a']);
    },
  );

  test(
    'a failed reload after a revoke keeps the list and sets refreshError',
    () async {
      final service = FakeInvitationService(
        invitations: [
          _invitation('a', 'a@x.test'),
          _invitation('b', 'b@x.test'),
        ],
      );
      final controller = InvitationsController(service, _league);
      await controller.load();

      // The revoke succeeds, then the reload fails.
      service.listError = const Network();
      final result = await controller.revoke('a');

      expect(result, isA<Ok<void>>());
      expect(controller.refreshError, isA<Network>());
      // The list keeps what it showed before the revoke: the reload failed.
      expect(controller.invitations.map((i) => i.id), ['b', 'a']);
      expect(controller.state, ViewState.ready);
    },
  );

  test(
    'a second revoke of the same invitation in flight makes no call',
    () async {
      final service = _GatedRevoke();
      final controller = InvitationsController(service, _league);

      final first = controller.revoke('a');
      expect(controller.isBusy('a'), isTrue);
      final second = await controller.revoke('a');

      expect(
        (second as Err<void>).error,
        const Conflict(ConflictKind.businessRuleViolation),
      );
      expect(service.recorder.countOf('revoke'), 1);
      service.gate.complete(const Ok<void>(null));
      await first;
      expect(controller.isBusy('a'), isFalse);
    },
  );
}

/// A revoke call that stays in flight until the test completes [gate].
class _GatedRevoke extends FakeInvitationService {
  final gate = Completer<Result<void>>();

  @override
  Future<Result<void>> revoke(String invitationId) {
    recorder.record('revoke', [invitationId]);
    return gate.future;
  }
}
