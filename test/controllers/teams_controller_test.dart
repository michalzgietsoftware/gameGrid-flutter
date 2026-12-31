import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/teams_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/services/team_link_service.dart';

import '../fakes/fake_team_link_service.dart';
import '../fakes/fake_team_service.dart';

/// The arguments of the last recorded call to [method] (the reloads are recorded as `list`).
List<Object?> _argsOf(FakeTeamService fake, String method) =>
    fake.recorder.calls.lastWhere((c) => c.method == method).args;

/// The arguments of the last recorded link call to [method].
List<Object?> _linkArgs(FakeTeamLinkService fake, String method) =>
    fake.recorder.calls.lastWhere((c) => c.method == method).args;

Team _team(String id, String name, {String leagueId = 'l1', String? logo}) =>
    Team(id: id, leagueId: leagueId, name: name, logoUrl: logo);

/// Lets the add succeed, then makes the reload fail (the network drops after the write).
class _ListFailsAfterAdd extends FakeTeamService {
  _ListFailsAfterAdd({super.teams});

  @override
  Future<Result<Team>> add(
    String leagueId, {
    required String name,
    String? logoUrl,
  }) async {
    final result = await super.add(leagueId, name: name, logoUrl: logoUrl);
    listError = const Network();
    return result;
  }
}

/// Holds [requestLink] until [gate] completes.
class _GatedRequestLink extends FakeTeamLinkService {
  _GatedRequestLink(this.gate, {super.teams});

  final Completer<void> gate;

  @override
  Future<Result<TeamLinkResult>> requestLink({
    required String teamId,
    required String teamProfileId,
  }) async {
    await gate.future;
    return super.requestLink(teamId: teamId, teamProfileId: teamProfileId);
  }
}

void main() {
  group('TeamsController', () {
    test(
      'load fetches the league teams ordered by name and ends ready',
      () async {
        final fake = FakeTeamService(
          teams: [
            _team('t1', 'Zebras'),
            _team('t2', 'Antelopes'),
            _team('t3', 'Other league team', leagueId: 'l2'),
          ],
        );
        final controller = TeamsController(fake, 'l1');

        final states = <ViewState>[];
        controller.addListener(() => states.add(controller.state));
        await controller.load();

        expect(states, [ViewState.loading, ViewState.ready]);
        expect(controller.teams.map((t) => t.name), ['Antelopes', 'Zebras']);
        expect(fake.recorder.calls.single.args, ['l1']);
        controller.dispose();
      },
    );

    test('teams is an unmodifiable view', () async {
      final controller = TeamsController(
        FakeTeamService(teams: [_team('t1', 'A')]),
        'l1',
      );
      await controller.load();

      expect(
        () => controller.teams.add(_team('t9', 'X')),
        throwsUnsupportedError,
      );
      controller.dispose();
    });

    test(
      'load error keeps the AppError, clears nothing else, retry recovers',
      () async {
        final fake = FakeTeamService(teams: [_team('t1', 'A')])
          ..listError = const Network();
        final controller = TeamsController(fake, 'l1');

        await controller.load();
        expect(controller.state, ViewState.error);
        expect(controller.error, isA<Network>());
        expect(controller.teams, isEmpty);

        fake.listError = null;
        await controller.load();
        expect(controller.state, ViewState.ready);
        expect(controller.error, isNull);
        expect(controller.teams.map((t) => t.name), ['A']);
        controller.dispose();
      },
    );

    test('add appends the new team and reloads the list', () async {
      final fake = FakeTeamService(teams: [_team('t1', 'Antelopes')]);
      final controller = TeamsController(fake, 'l1');
      await controller.load();

      final result = await controller.add('Bears', 'https://x/logo.png');

      expect(result, isA<Ok<Team>>());
      expect(controller.teams.map((t) => t.name), ['Antelopes', 'Bears']);
      expect(controller.teams.last.logoUrl, 'https://x/logo.png');
      expect(fake.recorder.countOf('add'), 1);
      expect(_argsOf(fake, 'add'), ['l1', 'Bears', 'https://x/logo.png']);
      expect(fake.recorder.countOf('list'), 2);
      expect(controller.state, ViewState.ready);
      controller.dispose();
    });

    test(
      'add with a duplicate name returns the Conflict and does not reload',
      () async {
        final fake = FakeTeamService(teams: [_team('t1', 'Bears')]);
        final controller = TeamsController(fake, 'l1');
        await controller.load();

        final result = await controller.add('Bears', null);

        expect(result, isA<Err<Team>>());
        expect((result as Err<Team>).error, isA<Conflict>());
        expect(controller.teams.map((t) => t.name), ['Bears']);
        expect(fake.recorder.countOf('list'), 1);
        controller.dispose();
      },
    );

    test('update delegates with the team id and reloads', () async {
      final fake = FakeTeamService(teams: [_team('t1', 'Bears')]);
      final controller = TeamsController(fake, 'l1');
      await controller.load();

      final result = await controller.update(
        controller.teams.single,
        name: 'Lions',
      );

      expect(result, isA<Ok<Team>>());
      expect(_argsOf(fake, 'update'), ['t1', 'Lions', null, false]);
      expect(controller.teams.map((t) => t.name), ['Lions']);
      controller.dispose();
    });

    test('update passes clearLogo through and clears the logo', () async {
      final fake = FakeTeamService(
        teams: [_team('t1', 'Bears', logo: 'https://a.io/b.png')],
      );
      final controller = TeamsController(fake, 'l1');
      await controller.load();

      await controller.update(controller.teams.single, clearLogo: true);

      expect(_argsOf(fake, 'update'), ['t1', null, null, true]);
      expect(controller.teams.single.logoUrl, isNull);
      controller.dispose();
    });

    test('remove deletes the team and refreshes the list', () async {
      final fake = FakeTeamService(teams: [_team('t1', 'Bears')]);
      final controller = TeamsController(fake, 'l1');
      await controller.load();

      final result = await controller.remove(controller.teams.single);

      expect(result, isA<Ok<void>>());
      expect(fake.recorder.countOf('delete'), 1);
      expect(controller.teams, isEmpty);
      controller.dispose();
    });

    test('a failed remove returns the error and keeps the list', () async {
      final fake = FakeTeamService(teams: [_team('t1', 'Bears')])
        ..deleteError = const Forbidden();
      final controller = TeamsController(fake, 'l1');
      await controller.load();

      final result = await controller.remove(controller.teams.single);

      expect((result as Err<void>).error, isA<Forbidden>());
      expect(controller.teams.map((t) => t.name), ['Bears']);
      expect(fake.recorder.countOf('list'), 1);
      expect(controller.state, ViewState.ready);
      controller.dispose();
    });

    test('mutation Ok, refresh Err keeps the list', () async {
      final fake = _ListFailsAfterAdd(teams: [_team('t1', 'Antelopes')]);
      final controller = TeamsController(fake, 'l1');
      await controller.load();

      final result = await controller.add('Bears', null);

      expect(result, isA<Ok<Team>>());
      expect(controller.state, ViewState.ready);
      expect(controller.error, isNull);
      expect(controller.refreshError, isA<Network>());
      expect(controller.teams.map((t) => t.name), ['Antelopes']);

      fake.listError = null;
      await controller.load();
      expect(controller.refreshError, isNull);
      expect(controller.teams.map((t) => t.name), ['Antelopes', 'Bears']);
      controller.dispose();
    });

    test('load after dispose does not notify or throw', () async {
      final controller = TeamsController(FakeTeamService(), 'l1');
      controller.dispose();
      await controller.load();
      expect(controller.state, ViewState.idle);
    });
  });

  group('links (S98)', () {
    TeamLinkRequest request(String id, String teamId) => TeamLinkRequest(
      id: id,
      teamId: teamId,
      teamProfileId: 'p1',
      status: TeamLinkStatus.pending,
    );

    test('pendingByTeam is loaded with the list, keyed by team id', () async {
      final links = FakeTeamLinkService(requests: [request('r1', 't1')]);
      final controller = TeamsController(
        FakeTeamService(teams: [_team('t1', 'Bears'), _team('t2', 'Lions')]),
        'l1',
        links: links,
      );
      await controller.load();

      expect(controller.pendingByTeam.keys, ['t1']);
      expect(controller.pendingByTeam['t1']!.id, 'r1');
      expect(links.recorder.calls.first.args, ['l1']);
      expect(() => controller.pendingByTeam.clear(), throwsUnsupportedError);
      controller.dispose();
    });

    test('without links there is no read and the map is empty', () async {
      final controller = TeamsController(
        FakeTeamService(teams: [_team('t1', 'Bears')]),
        'l1',
      );
      await controller.load();

      expect(controller.pendingByTeam, isEmpty);
      expect(controller.state, ViewState.ready);
      controller.dispose();
    });

    test('a failed pending read is ignored: list ready, no map', () async {
      final links = FakeTeamLinkService()..pendingError = const Forbidden();
      final controller = TeamsController(
        FakeTeamService(teams: [_team('t1', 'Bears')]),
        'l1',
        links: links,
      );
      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.error, isNull);
      expect(controller.teams.map((t) => t.name), ['Bears']);
      expect(controller.pendingByTeam, isEmpty);
      controller.dispose();
    });

    test('revokeRequest cancels the pending request and refreshes', () async {
      final links = FakeTeamLinkService(requests: [request('r1', 't1')]);
      final fake = FakeTeamService(teams: [_team('t1', 'Bears')]);
      final controller = TeamsController(fake, 'l1', links: links);
      await controller.load();

      final result = await controller.revokeRequest(controller.teams.single);

      expect(result, isA<Ok<void>>());
      expect(_linkArgs(links, 'revoke'), ['r1']);
      expect(fake.recorder.countOf('list'), 2);
      controller.dispose();
    });

    test('revokeRequest without a pending request makes no call', () async {
      final links = FakeTeamLinkService();
      final controller = TeamsController(
        FakeTeamService(teams: [_team('t1', 'Bears')]),
        'l1',
        links: links,
      );
      await controller.load();

      final result = await controller.revokeRequest(controller.teams.single);

      final error = (result as Err<void>).error;
      expect(error, isA<Conflict>());
      expect((error as Conflict).kind, ConflictKind.linkRequestNotPending);
      expect(links.recorder.countOf('revoke'), 0);
      controller.dispose();
    });

    test('revokeRequest without links is refused with no call', () async {
      final controller = TeamsController(
        FakeTeamService(teams: [_team('t1', 'Bears')]),
        'l1',
      );
      await controller.load();

      final result = await controller.revokeRequest(controller.teams.single);

      final error = (result as Err<void>).error;
      expect(error, isA<Conflict>());
      expect((error as Conflict).kind, ConflictKind.businessRuleViolation);
      controller.dispose();
    });

    test('a failed revoke is returned and the list is kept', () async {
      final links = FakeTeamLinkService(requests: [request('r1', 't1')])
        ..revokeError = const Forbidden();
      final fake = FakeTeamService(teams: [_team('t1', 'Bears')]);
      final controller = TeamsController(fake, 'l1', links: links);
      await controller.load();

      final result = await controller.revokeRequest(controller.teams.single);

      expect((result as Err<void>).error, isA<Forbidden>());
      expect(controller.teams.map((t) => t.name), ['Bears']);
      expect(fake.recorder.countOf('list'), 1);
      controller.dispose();
    });

    test('unlink removes the link and refreshes', () async {
      final links = FakeTeamLinkService();
      final fake = FakeTeamService(teams: [_team('t1', 'Bears')]);
      final controller = TeamsController(fake, 'l1', links: links);
      await controller.load();

      final result = await controller.unlink(controller.teams.single);

      expect(result, isA<Ok<void>>());
      expect(_linkArgs(links, 'unlink'), ['t1']);
      expect(fake.recorder.countOf('list'), 2);
      controller.dispose();
    });

    test('unlink without links is refused with no call', () async {
      final controller = TeamsController(
        FakeTeamService(teams: [_team('t1', 'Bears')]),
        'l1',
      );
      await controller.load();

      final result = await controller.unlink(controller.teams.single);

      expect((result as Err<void>).error, isA<Conflict>());
      controller.dispose();
    });

    test('a second unlink of the same team in flight is refused', () async {
      final links = _GatedLinks()..gate = Completer<void>();
      final controller = TeamsController(
        FakeTeamService(teams: [_team('t1', 'Bears')]),
        'l1',
        links: links,
      );
      await controller.load();
      final team = controller.teams.single;

      final first = controller.unlink(team);
      final second = await controller.unlink(team);

      expect(second, isA<Err<void>>());
      links.gate!.complete();
      expect(await first, isA<Ok<void>>());
      expect(links.recorder.countOf('unlink'), 1);
      controller.dispose();
    });
  });

  group('refresh (S98)', () {
    test(
      're-reads the list and the pending map without a loading state',
      () async {
        final teamService = FakeTeamService(teams: [_team('t1', 'Bears')]);
        final links = FakeTeamLinkService(teams: teamService);
        final controller = TeamsController(teamService, 'l1', links: links);
        await controller.load();
        expect(controller.pendingByTeam, isEmpty);

        // The link request lands on the server after the add returned.
        links.requests.add(
          const TeamLinkRequest(
            id: 'r1',
            teamId: 't1',
            teamProfileId: 'p1',
            status: TeamLinkStatus.pending,
          ),
        );
        final states = <ViewState>[];
        controller.addListener(() => states.add(controller.state));

        await controller.refresh();

        expect(controller.pendingByTeam.keys, ['t1']);
        expect(controller.state, ViewState.ready);
        expect(states, everyElement(ViewState.ready));
        expect(controller.refreshError, isNull);
        controller.dispose();
      },
    );

    test(
      'a failed list keeps the teams and sets refreshError, no throw',
      () async {
        final teamService = FakeTeamService(teams: [_team('t1', 'Bears')]);
        final controller = TeamsController(teamService, 'l1');
        await controller.load();

        teamService.listError = const Network();
        await controller.refresh();

        expect(controller.teams.map((t) => t.name), ['Bears']);
        expect(controller.refreshError, isA<Network>());
        expect(controller.state, ViewState.ready);
        controller.dispose();
      },
    );
  });

  group('invitations (S140)', () {
    Team declined(String id, String name) => Team(
      id: id,
      leagueId: 'l1',
      name: name,
      addedForLink: true,
      linkDeclinedAt: DateTime.utc(2027, 1, 2),
    );

    TeamLinkRequest declinedRequest(String teamId, String profileId) =>
        TeamLinkRequest(
          id: 'declined-$teamId',
          teamId: teamId,
          teamProfileId: profileId,
          status: TeamLinkStatus.declined,
        );

    test('activeTeamCount leaves out the declined entries', () async {
      final controller = TeamsController(
        FakeTeamService(teams: [_team('t1', 'Bears'), declined('t2', 'Lions')]),
        'l1',
      );
      await controller.load();

      expect(controller.teams, hasLength(2));
      expect(controller.activeTeamCount, 1);
      controller.dispose();
    });

    test(
      'renewInvitation sends the profile of the declined request and refreshes',
      () async {
        final fake = FakeTeamService(teams: [declined('t2', 'Lions')]);
        final links = FakeTeamLinkService(teams: fake)
          ..declined.add(declinedRequest('t2', 'p7'));
        final controller = TeamsController(fake, 'l1', links: links);
        await controller.load();

        final result = await controller.renewInvitation(
          controller.teams.single,
        );

        expect(result, isA<Ok<void>>());
        final renew = links.recorder.calls.singleWhere(
          (c) => c.method == 'requestLink',
        );
        expect(renew.args, ['t2', 'p7']);
        expect(controller.teams.single.isDeclined, isFalse);
        expect(controller.activeTeamCount, 1);
        controller.dispose();
      },
    );

    test('a second renewInvitation for a team in flight is refused, no second call', () async {
      final fake = FakeTeamService(teams: [declined('t2', 'Lions')]);
      final gate = Completer<void>();
      final links = _GatedRequestLink(gate, teams: fake)
        ..declined.add(declinedRequest('t2', 'p7'));
      final controller = TeamsController(fake, 'l1', links: links);
      await controller.load();
      final team = controller.teams.single;

      final first = controller.renewInvitation(team);
      final second = controller.renewInvitation(team);
      gate.complete();

      expect(await first, isA<Ok<void>>());
      expect(((await second) as Err<void>).error, isA<Conflict>());
      expect(links.recorder.countOf('requestLink'), 1);
      controller.dispose();
    });

    test(
      'renewInvitation without a declined request is refused, no call',
      () async {
        final links = FakeTeamLinkService();
        final controller = TeamsController(
          FakeTeamService(teams: [_team('t1', 'Bears')]),
          'l1',
          links: links,
        );
        await controller.load();

        final result = await controller.renewInvitation(
          controller.teams.single,
        );

        expect((result as Err<void>).error, isA<Conflict>());
        expect(links.recorder.countOf('requestLink'), 0);
        controller.dispose();
      },
    );

    test('renewInvitation without links is refused, no call', () async {
      final controller = TeamsController(
        FakeTeamService(teams: [declined('t2', 'Lions')]),
        'l1',
      );
      await controller.load();

      final result = await controller.renewInvitation(controller.teams.single);

      expect((result as Err<void>).error, isA<Conflict>());
      controller.dispose();
    });
  });
}

/// Holds the unlink until the test completes [gate].
class _GatedLinks extends FakeTeamLinkService {
  Completer<void>? gate;

  @override
  Future<Result<void>> unlink(String teamId) async {
    await gate?.future;
    return super.unlink(teamId);
  }
}
