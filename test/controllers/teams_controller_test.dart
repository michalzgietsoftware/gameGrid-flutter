import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/teams_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team.dart';

import '../fakes/fake_team_service.dart';

/// The arguments of the last recorded call to [method] (the reloads are recorded as `list`).
List<Object?> _argsOf(FakeTeamService fake, String method) =>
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

    test('remove anonymises the team and refreshes the list', () async {
      final fake = FakeTeamService(teams: [_team('t1', 'Bears')]);
      final controller = TeamsController(fake, 'l1');
      await controller.load();

      final result = await controller.remove(controller.teams.single);

      expect(result, isA<Ok<void>>());
      expect(fake.recorder.countOf('anonymizeDelete'), 1);
      expect(controller.teams.map((t) => t.name), ['[Deleted Team] Bears']);
      controller.dispose();
    });

    test('a failed remove returns the error and keeps the list', () async {
      final fake = FakeTeamService(teams: [_team('t1', 'Bears')])
        ..anonymizeDeleteError = const Forbidden();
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
}
