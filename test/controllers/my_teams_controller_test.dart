import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/account_roles_controller.dart';
import 'package:game_grid/controllers/my_teams_controller.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/consent_texts.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/team_profile.dart';
import 'package:game_grid/services/remote_config_service.dart';

import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_auth_service.dart';
import '../fakes/fake_remote_config_service.dart';
import '../fakes/fake_team_profile_service.dart';
import '../helpers/test_dependencies.dart';

TeamProfile _team(String id, String name, {TeamManagerRole? role}) =>
    TeamProfile(
      id: id,
      name: name,
      isPublic: false,
      myRole: role ?? TeamManagerRole.owner,
    );

/// Lets the create succeed, then makes the reload fail (the network drops after the write).
class _ListFailsAfterCreate extends FakeTeamProfileService {
  @override
  Future<Result<TeamProfile>> create({
    required String name,
    String? city,
    String? description,
    required String declarationVersion,
  }) async {
    final result = await super.create(
      name: name,
      city: city,
      description: description,
      declarationVersion: declarationVersion,
    );
    myTeamsError = const Network();
    return result;
  }
}

MyTeamsController _controller(
  FakeTeamProfileService teams, {
  FakeRemoteConfigService? config,
}) => MyTeamsController(teams, config ?? FakeRemoteConfigService());

void main() {
  group('MyTeamsController', () {
    test('load reads the limit and the teams and ends ready', () async {
      final teams = FakeTeamProfileService(
        teams: [_team('p2', 'Zebras'), _team('p1', 'Antelopes')],
      );
      final config = FakeRemoteConfigService()
        ..values[RemoteConfigKeys.maxTeamsPerManager] = 5;
      final controller = _controller(teams, config: config);

      final states = <ViewState>[];
      controller.addListener(() => states.add(controller.state));
      await controller.load();

      expect(states, [ViewState.loading, ViewState.ready]);
      expect(controller.limit, 5);
      expect(controller.teams.map((t) => t.name), ['Antelopes', 'Zebras']);
      expect(config.recorder.calls.single.args, [
        RemoteConfigKeys.maxTeamsPerManager,
        RemoteConfigKeys.maxTeamsPerManagerDefault,
      ]);
      controller.dispose();
    });

    test(
      'the seeded default limit applies before and without a value',
      () async {
        final controller = _controller(FakeTeamProfileService());
        expect(controller.limit, RemoteConfigKeys.maxTeamsPerManagerDefault);
        await controller.load();
        expect(controller.limit, 3);
        controller.dispose();
      },
    );

    test('canCreate is false at the limit and true below it', () async {
      final teams = FakeTeamProfileService(
        teams: [_team('p1', 'A'), _team('p2', 'B')],
        teamLimit: 3,
      );
      final config = FakeRemoteConfigService()
        ..values[RemoteConfigKeys.maxTeamsPerManager] = 2;
      final controller = _controller(teams, config: config);
      await controller.load();
      expect(controller.canCreate, isFalse);

      config.values[RemoteConfigKeys.maxTeamsPerManager] = 3;
      await controller.load();
      expect(controller.canCreate, isTrue);
      controller.dispose();
    });

    test('teams is an unmodifiable view', () async {
      final controller = _controller(
        FakeTeamProfileService(teams: [_team('p1', 'A')]),
      );
      await controller.load();
      expect(
        () => controller.teams.add(_team('p2', 'B')),
        throwsUnsupportedError,
      );
      controller.dispose();
    });

    test('load error is kept and a retry recovers', () async {
      final teams = FakeTeamProfileService(teams: [_team('p1', 'A')])
        ..myTeamsError = const Network();
      final controller = _controller(teams);

      await controller.load();
      expect(controller.state, ViewState.error);
      expect(controller.error, isA<Network>());

      teams.myTeamsError = null;
      await controller.load();
      expect(controller.state, ViewState.ready);
      expect(controller.teams, hasLength(1));
      controller.dispose();
    });

    test(
      'create sends the declaration version and refreshes the list',
      () async {
        final teams = FakeTeamProfileService();
        final controller = _controller(teams);
        await controller.load();

        final result = await controller.create(
          name: '  Aces  ',
          city: ' Kraków ',
          description: '   ',
        );

        expect(result, isA<Ok<TeamProfile>>());
        expect(
          teams.recorder.calls.lastWhere((c) => c.method == 'create').args,
          ['Aces', 'Kraków', null, TeamDeclaration.version],
        );
        expect(controller.teams.map((t) => t.name), ['Aces']);
        expect(teams.recorder.countOf('myTeams'), 2);
        controller.dispose();
      },
    );

    test('create with an empty name is Validation and makes no call', () async {
      final teams = FakeTeamProfileService();
      final controller = _controller(teams);

      final result = await controller.create(name: '   ');

      expect(result, isA<Err<TeamProfile>>());
      final error = (result as Err<TeamProfile>).error as Validation;
      expect(error.fieldErrors, {'name': 'required'});
      expect(teams.recorder.countOf('create'), 0);
      controller.dispose();
    });

    test(
      'create at the limit returns teamLimitReached from the server',
      () async {
        final teams = FakeTeamProfileService(
          teams: [_team('p1', 'A'), _team('p2', 'B'), _team('p3', 'C')],
        );
        final controller = _controller(teams);
        await controller.load();

        final result = await controller.create(name: 'Extra');

        expect(
          (result as Err<TeamProfile>).error,
          isA<Conflict>().having(
            (e) => e.kind,
            'kind',
            ConflictKind.teamLimitReached,
          ),
        );
        expect(controller.teams, hasLength(3));
        controller.dispose();
      },
    );

    test(
      'a failed refresh after create keeps the list and sets refreshError',
      () async {
        final teams = _ListFailsAfterCreate();
        final controller = _controller(teams);
        await controller.load();

        final result = await controller.create(name: 'Aces');

        expect(result, isA<Ok<TeamProfile>>());
        expect(controller.state, ViewState.ready);
        expect(controller.teams, isEmpty);
        expect(controller.refreshError, isA<Network>());
        controller.dispose();
      },
    );

    test('delete removes the team and refreshes the list', () async {
      final teams = FakeTeamProfileService(
        teams: [_team('p1', 'A'), _team('p2', 'B')],
      );
      final controller = _controller(teams);
      await controller.load();

      final result = await controller.delete('p1');

      expect(result, isA<Ok<void>>());
      expect(controller.teams.map((t) => t.id), ['p2']);
      controller.dispose();
    });

    test(
      'a manager who is not the owner gets NotFound and the list is kept',
      () async {
        final teams = FakeTeamProfileService(
          teams: [_team('p1', 'A', role: TeamManagerRole.manager)],
        );
        final controller = _controller(teams);
        await controller.load();

        final result = await controller.delete('p1');

        expect(result, isA<Err<void>>());
        expect((result as Err<void>).error, isA<NotFound>());
        expect(controller.teams, hasLength(1));
        expect(teams.recorder.countOf('myTeams'), 1);
        controller.dispose();
      },
    );

    test('no notification after dispose', () async {
      final controller = _controller(FakeTeamProfileService());
      final future = controller.load();
      controller.dispose();
      await future;
      expect(controller.teams, isEmpty);
    });
  });

  group('create and the team owner role (S138)', () {
    test(
      'a refusal without the team owner role is accountRoleRequired',
      () async {
        final teams = FakeTeamProfileService()..createError = const Forbidden();
        final roles = signedInAccountRoles(FakeAccountRoleService());
        await Future<void>.delayed(Duration.zero);
        final c = MyTeamsController(
          teams,
          FakeRemoteConfigService(),
          accountRoles: roles,
        );
        final result = await c.create(name: 'Team A');
        expect(
          (result as Err<TeamProfile>).error,
          const Conflict(ConflictKind.accountRoleRequired),
        );
        expect(roles.has(AccountRole.teamOwner), isFalse);
      },
    );

    test('a refusal with the role held stays Forbidden (for example an unconfirmed e-mail)', () async {
      final teams = FakeTeamProfileService()..createError = const Forbidden();
      final roles = signedInAccountRoles(
        FakeAccountRoleService(roles: {AccountRole.teamOwner}),
      );
      await Future<void>.delayed(Duration.zero);
      final c = MyTeamsController(
        teams,
        FakeRemoteConfigService(),
        accountRoles: roles,
      );
      final result = await c.create(name: 'Team A');
      expect((result as Err<TeamProfile>).error, const Forbidden());
    });

    test('a refusal before the roles are read stays Forbidden', () async {
      final teams = FakeTeamProfileService()..createError = const Forbidden();
      final roles = AccountRolesController(
        FakeAccountRoleService(),
        SessionController(FakeAuthService()),
      );
      final c = MyTeamsController(
        teams,
        FakeRemoteConfigService(),
        accountRoles: roles,
      );
      final result = await c.create(name: 'Team A');
      expect((result as Err<TeamProfile>).error, const Forbidden());
    });
  });
}
