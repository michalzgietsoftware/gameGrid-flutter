import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/notifications_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/invitation_answer.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/models/my_league_invitation.dart';
import 'package:game_grid/models/my_referee_assignment.dart';
import 'package:game_grid/models/team_link_request.dart';

import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_invitation_accept_service.dart';
import '../fakes/fake_match_referee_service.dart';
import '../fakes/fake_team_link_service.dart';
import '../helpers/test_dependencies.dart';

TeamLinkRequest _request(String id, DateTime? createdAt) => TeamLinkRequest(
  id: id,
  teamId: 'team-$id',
  teamProfileId: 'p1',
  status: TeamLinkStatus.pending,
  createdAt: createdAt,
  profileName: 'Blue Foxes',
  leagueName: 'Summer Cup',
  season: '2027',
);

MyLeagueInvitation _invitation(String id, DateTime createdAt) =>
    MyLeagueInvitation(
      id: id,
      leagueName: 'Autumn Cup',
      season: '2026',
      role: LeagueRole.viewer,
      invitedByName: 'Anna Owner',
      createdAt: createdAt,
    );

MyRefereeAssignment _assignment(
  String matchId, {
  RefereeStatus status = RefereeStatus.pending,
  DateTime? scheduledAt,
}) => MyRefereeAssignment(
  matchId: matchId,
  leagueName: 'Winter Cup',
  seasonName: 'Season 2027',
  homeTeamName: 'Home $matchId',
  awayTeamName: 'Away $matchId',
  scheduledAt: scheduledAt ?? DateTime.utc(2027, 3, 1, 18),
  status: status,
);

/// Builds the controller on fakes. The roles are signed in (the controller reads them as they are).
class _Fakes {
  _Fakes({
    this.roles = const {},
    List<TeamLinkRequest> requests = const [],
    List<MyRefereeAssignment> assignments = const [],
    List<MyLeagueInvitation> invitations = const [],
  }) : links = FakeTeamLinkService(requests: [...requests]),
       referees = FakeMatchRefereeService()..myRows = [...assignments],
       invites = FakeInvitationAcceptService()..invitations = [...invitations];

  final Set<AccountRole> roles;
  final FakeTeamLinkService links;
  final FakeMatchRefereeService referees;
  final FakeInvitationAcceptService invites;

  Future<NotificationsController> build() async {
    final accountRoles = signedInAccountRoles(
      FakeAccountRoleService(roles: roles),
    );
    await accountRoles.refresh();
    final c = NotificationsController(links, referees, accountRoles, invites);
    await c.load();
    return c;
  }
}

void main() {
  group('items', () {
    test('a league request and a referee assignment, newest first', () async {
      final fakes = _Fakes(
        roles: {AccountRole.referee},
        requests: [_request('r1', DateTime.utc(2027, 1, 10))],
        assignments: [_assignment('m1', scheduledAt: DateTime.utc(2027, 1, 5))],
      );
      final c = await fakes.build();

      expect(c.state, ViewState.ready);
      expect(c.items.map((i) => i.id), ['r1', 'm1']);
      expect(c.items.first, isA<TeamLinkItem>());
      expect(c.items.last, isA<RefereeAssignmentItem>());
      expect(c.showSection, isTrue);
    });

    test('a request without a creation time sorts last', () async {
      final fakes = _Fakes(
        requests: [
          _request('none', null),
          _request('old', DateTime.utc(2026, 1, 1)),
          _request('new', DateTime.utc(2026, 6, 1)),
        ],
      );
      final c = await fakes.build();

      expect(c.items.map((i) => i.id), ['new', 'old', 'none']);
    });

    test('a referee assignment that is confirmed is not an item', () async {
      final fakes = _Fakes(
        roles: {AccountRole.referee},
        assignments: [_assignment('m1', status: RefereeStatus.confirmed)],
      );
      final c = await fakes.build();

      expect(c.items, isEmpty);
      expect(c.showSection, isFalse);
    });

    test('nothing pending: no items and the section is not shown', () async {
      final c = await _Fakes().build();

      expect(c.state, ViewState.ready);
      expect(c.items, isEmpty);
      expect(c.showSection, isFalse);
      expect(c.settled, isTrue);
    });

    test('the referee read is not called without the referee role', () async {
      final fakes = _Fakes(
        roles: {AccountRole.teamOwner},
        requests: [_request('r1', DateTime.utc(2027, 1, 10))],
        assignments: [_assignment('m1')],
      );
      final c = await fakes.build();

      expect(fakes.referees.recorder.countOf('myAssignments'), 0);
      expect(c.items.map((i) => i.id), ['r1']);
    });

    test('a failed league read is an error, shown with retry', () async {
      final fakes = _Fakes()..links.incomingError = const Network();
      final c = await fakes.build();

      expect(c.state, ViewState.error);
      expect(c.error, isA<Network>());
      expect(c.showSection, isTrue);
      expect(c.settled, isTrue);

      fakes.links.incomingError = null;
      await c.load();
      expect(c.state, ViewState.ready);
      expect(c.error, isNull);
    });

    test(
      'one failing source keeps the items of the others next to the error',
      () async {
        final fakes = _Fakes(
          roles: {AccountRole.referee},
          requests: [_request('r1', DateTime.utc(2027, 1, 10))],
          assignments: [
            _assignment('m1', scheduledAt: DateTime.utc(2027, 1, 5)),
          ],
          invitations: [_invitation('i1', DateTime.utc(2027, 1, 12))],
        )..referees.myAssignmentsError = const Network();
        final c = await fakes.build();

        expect(c.state, ViewState.error);
        expect(c.error, isA<Network>());
        expect(c.items.map((i) => i.id), ['i1', 'r1']);
        expect(c.showSection, isTrue);

        fakes.links.incomingError = const Forbidden();
        fakes.referees.myAssignmentsError = null;
        await c.refresh();
        expect(c.error, isA<Forbidden>());
        expect(c.items.map((i) => i.id), ['i1', 'm1']);

        fakes.links.incomingError = null;
        await c.load();
        expect(c.state, ViewState.ready);
        expect(c.error, isNull);
        expect(c.items.map((i) => i.id), ['i1', 'r1', 'm1']);
      },
    );

    test('a failed referee read is an error', () async {
      final fakes = _Fakes(roles: {AccountRole.referee})
        ..referees.myAssignmentsError = const Network();
      final c = await fakes.build();

      expect(c.state, ViewState.error);
      expect(c.error, isA<Network>());
    });

    test(
      'a retry after a failure keeps the section shown while it runs',
      () async {
        final fakes = _Fakes()..links.incomingError = const Network();
        final c = await fakes.build();
        expect(c.showSection, isTrue);

        final gate = Completer<void>();
        final links = _GatedRead(gate)..incomingError = null;
        final accountRoles = signedInAccountRoles(FakeAccountRoleService());
        await accountRoles.refresh();
        final retry = NotificationsController(
          links,
          FakeMatchRefereeService(),
          accountRoles,
          FakeInvitationAcceptService(),
        );
        links.incomingError = const Network();
        await retry.load();
        expect(retry.showSection, isTrue);

        links.holding = true;
        final pending = retry.load();
        expect(retry.state, ViewState.loading);
        expect(retry.showSection, isTrue);
        links.incomingError = null;
        gate.complete();
        await pending;

        expect(retry.state, ViewState.ready);
        expect(retry.showSection, isFalse);
      },
    );

    test('refresh reads again without the loading state', () async {
      final fakes = _Fakes(
        requests: [_request('r1', DateTime.utc(2027, 1, 10))],
      );
      final c = await fakes.build();
      final states = <ViewState>[];
      c.addListener(() => states.add(c.state));

      fakes.links.requests.add(_request('r2', DateTime.utc(2027, 1, 11)));
      await c.refresh();

      expect(states, isNot(contains(ViewState.loading)));
      expect(c.items.map((i) => i.id), ['r2', 'r1']);
    });
  });

  group('league invitations (S142)', () {
    test(
      'an invitation is an item, sorted with the requests by creation',
      () async {
        final fakes = _Fakes(
          requests: [_request('r1', DateTime.utc(2027, 1, 10))],
          invitations: [_invitation('i1', DateTime.utc(2027, 1, 12))],
        );
        final c = await fakes.build();

        expect(c.items.map((i) => i.id), ['i1', 'r1']);
        expect(c.items.first, isA<LeagueInvitationItem>());
        expect(c.showSection, isTrue);
      },
    );

    test('a failed invitation read is an error of the controller', () async {
      final fakes = _Fakes(
        invitations: [_invitation('i1', DateTime.utc(2027))],
      );
      fakes.invites.readError = const Forbidden();
      final c = await fakes.build();

      expect(c.state, ViewState.error);
      expect(c.items, isEmpty);
    });

    test(
      'accept calls respond with accept true and removes the item',
      () async {
        final fakes = _Fakes(
          invitations: [_invitation('i1', DateTime.utc(2027))],
        );
        final c = await fakes.build();

        final result = await c.accept(c.items.single);

        expect(result, isA<Ok<void>>());
        expect(fakes.invites.answers.single, (id: 'i1', accept: true));
        expect(c.items, isEmpty);
      },
    );

    test(
      'decline calls respond with accept false and removes the item',
      () async {
        final fakes = _Fakes(
          invitations: [_invitation('i1', DateTime.utc(2027))],
        );
        final c = await fakes.build();

        final result = await c.decline(c.items.single);

        expect(result, isA<Ok<void>>());
        expect(fakes.invites.answers.single, (id: 'i1', accept: false));
        expect(c.items, isEmpty);
      },
    );

    test('a refused answer keeps the item and returns the error', () async {
      final fakes = _Fakes(invitations: [_invitation('i1', DateTime.utc(2027))])
        ..invites.answerResult = const Err(
          Conflict(ConflictKind.invitationDeclined),
        );
      final c = await fakes.build();

      final result = await c.accept(c.items.single);

      expect((result as Err<void>).error, isA<Conflict>());
      expect(c.items.map((i) => i.id), ['i1']);
      expect(c.isBusy('i1'), isFalse);
    });

    test(
      'a second answer to the same invitation in flight is refused',
      () async {
        final gate = Completer<void>();
        final invites = _GatedInvitations(gate)
          ..invitations.add(_invitation('i1', DateTime.utc(2027)));
        final accountRoles = signedInAccountRoles(FakeAccountRoleService());
        await accountRoles.refresh();
        final c = NotificationsController(
          FakeTeamLinkService(),
          FakeMatchRefereeService(),
          accountRoles,
          invites,
        );
        await c.load();
        final item = c.items.single;

        final first = c.accept(item);
        expect(c.isBusy('i1'), isTrue);
        final second = await c.decline(item);

        expect(second, isA<Err<void>>());
        gate.complete();
        expect(await first, isA<Ok<void>>());
        expect(invites.recorder.countOf('respond'), 1);
      },
    );
  });

  group('answers', () {
    test(
      'accept a league request calls respond and removes the item',
      () async {
        final fakes = _Fakes(
          requests: [_request('r1', DateTime.utc(2027, 1, 10))],
        );
        final c = await fakes.build();

        final result = await c.accept(c.items.single);

        expect(result, isA<Ok<void>>());
        expect(fakes.links.recorder.calls.last.args, ['r1', true]);
        expect(c.items, isEmpty);
      },
    );

    test('decline a league request calls respond with accept false', () async {
      final fakes = _Fakes(
        requests: [_request('r1', DateTime.utc(2027, 1, 10))],
      );
      final c = await fakes.build();

      await c.decline(c.items.single);

      expect(fakes.links.recorder.calls.last.args, ['r1', false]);
      expect(c.items, isEmpty);
    });

    test('accept a referee assignment calls the match respond', () async {
      final fakes = _Fakes(
        roles: {AccountRole.referee},
        assignments: [_assignment('m1')],
      );
      final c = await fakes.build();

      final result = await c.accept(c.items.single);

      expect(result, isA<Ok<void>>());
      expect(fakes.referees.recorder.calls.last.args, ['m1', true]);
      expect(c.items, isEmpty);
    });

    test('decline a referee assignment calls the match respond', () async {
      final fakes = _Fakes(
        roles: {AccountRole.referee},
        assignments: [_assignment('m1')],
      );
      final c = await fakes.build();

      await c.decline(c.items.single);

      expect(fakes.referees.recorder.calls.last.args, ['m1', false]);
      expect(c.items, isEmpty);
    });

    test('a refused answer keeps the item and returns the error', () async {
      final fakes = _Fakes(
        requests: [_request('r1', DateTime.utc(2027, 1, 10))],
      )..links.respondError = const Forbidden();
      final c = await fakes.build();

      final result = await c.accept(c.items.single);

      expect(result, isA<Err<void>>());
      expect((result as Err<void>).error, isA<Forbidden>());
      expect(c.items.map((i) => i.id), ['r1']);
      expect(c.isBusy('r1'), isFalse);
    });

    test('a second answer for the same item in flight is refused', () async {
      final gate = Completer<void>();
      final links = _GatedLinks(gate)
        ..requests.add(_request('r1', DateTime.utc(2027, 1, 10)));
      final accountRoles = signedInAccountRoles(FakeAccountRoleService());
      await accountRoles.refresh();
      final c = NotificationsController(
        links,
        FakeMatchRefereeService(),
        accountRoles,
        FakeInvitationAcceptService(),
      );
      await c.load();
      final item = c.items.single;

      final first = c.accept(item);
      expect(c.isBusy('r1'), isTrue);
      final second = await c.decline(item);

      expect(second, isA<Err<void>>());
      gate.complete();
      expect(await first, isA<Ok<void>>());
      // Only the first answer reached the service.
      expect(links.recorder.countOf('respond'), 1);
      expect(c.isBusy('r1'), isFalse);
    });
  });
}

/// Holds the answer to a league request until [gate] completes.
class _GatedLinks extends FakeTeamLinkService {
  _GatedLinks(this.gate);

  final Completer<void> gate;

  @override
  Future<Result<void>> respond(String requestId, {required bool accept}) async {
    await gate.future;
    return super.respond(requestId, accept: accept);
  }
}

/// Holds the league read until [gate] completes.
class _GatedRead extends FakeTeamLinkService {
  _GatedRead(this.gate);

  final Completer<void> gate;

  /// Only the reads started while this is true wait for [gate].
  bool holding = false;

  @override
  Future<Result<List<TeamLinkRequest>>> incomingRequests() async {
    if (holding) await gate.future;
    return super.incomingRequests();
  }
}

/// Holds the answer to an invitation until [gate] completes.
class _GatedInvitations extends FakeInvitationAcceptService {
  _GatedInvitations(this.gate);

  final Completer<void> gate;

  @override
  Future<Result<InvitationAnswer>> respond(
    String invitationId, {
    required bool accept,
  }) async {
    await gate.future;
    return super.respond(invitationId, accept: accept);
  }
}
