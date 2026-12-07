import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/teams_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team.dart';

import '../fakes/fake_team_service.dart';

Team _team(String id, String name, {String? logo}) =>
    Team(id: id, leagueId: 'l1', name: name, logoUrl: logo);

/// Holds the anonymising delete of the team with id [gatedId] until [gate] completes, so a second
/// call can arrive in flight. Other teams are not held.
class _GatedFake extends FakeTeamService {
  _GatedFake({super.teams});

  Completer<void>? gate;

  /// Calls that reached the service (counted on entry, before the gate).
  int starts = 0;

  @override
  Future<Result<void>> anonymizeDelete(Team team) async {
    starts++;
    final pending = gate;
    if (pending != null && team.id == 't1') await pending.future;
    return super.anonymizeDelete(team);
  }
}

void main() {
  group('TeamsController.remove (S28)', () {
    test(
      'anonymises through the service and refreshes the list with the new name',
      () async {
        final bears = _team('t1', 'Bears', logo: 'https://a.io/bears.png');
        final fake = FakeTeamService(teams: [bears]);
        final controller = TeamsController(fake, 'l1');
        await controller.load();

        final result = await controller.remove(bears);

        expect(result, isA<Ok<void>>());
        expect(fake.recorder.countOf('anonymizeDelete'), 1);
        expect(
          fake.recorder.calls
              .lastWhere((c) => c.method == 'anonymizeDelete')
              .args,
          [bears],
        );
        expect(fake.recorder.countOf('list'), 2);
        expect(controller.teams.single.name, '[Deleted Team] Bears');
        expect(controller.teams.single.logoUrl, isNull);
        expect(controller.teams.single.id, 't1');
        controller.dispose();
      },
    );

    test('a frozen league (Conflict) is refused: the list stays and is not reloaded', () async {
      final bears = _team('t1', 'Bears');
      final fake = FakeTeamService(teams: [bears])
        ..anonymizeDeleteError = const Conflict(
          ConflictKind.leagueStateForbidsTeamChange,
        );
      final controller = TeamsController(fake, 'l1');
      await controller.load();

      final result = await controller.remove(bears);

      expect(result, isA<Err<void>>());
      final error = (result as Err<void>).error;
      expect(error, isA<Conflict>());
      expect(
        (error as Conflict).kind,
        ConflictKind.leagueStateForbidsTeamChange,
      );
      expect(controller.teams.map((t) => t.name), ['Bears']);
      expect(fake.recorder.countOf('list'), 1);
      expect(controller.state, ViewState.ready);
      controller.dispose();
    });

    test('a network error is returned and keeps the list unchanged', () async {
      final bears = _team('t1', 'Bears');
      final fake = FakeTeamService(teams: [bears])
        ..anonymizeDeleteError = const Network();
      final controller = TeamsController(fake, 'l1');
      await controller.load();

      final result = await controller.remove(bears);

      expect((result as Err<void>).error, isA<Network>());
      expect(controller.teams.single.name, 'Bears');
      expect(fake.recorder.countOf('list'), 1);
      controller.dispose();
    });

    test('a second remove of the same team while in flight is refused without a service call', () async {
      final bears = _team('t1', 'Bears');
      final fake = _GatedFake(teams: [bears])..gate = Completer<void>();
      final controller = TeamsController(fake, 'l1');
      await controller.load();

      final first = controller.remove(bears);
      final second = await controller.remove(bears);

      expect(second, isA<Err<void>>());
      expect(
        (second as Err<void>).error,
        isA<Conflict>().having(
          (c) => c.kind,
          'kind',
          ConflictKind.businessRuleViolation,
        ),
      );
      expect(fake.starts, 1);

      fake.gate!.complete();
      expect(await first, isA<Ok<void>>());
      expect(fake.starts, 1);

      // The guard is released after the request: a later remove reaches the service again.
      fake.gate = null;
      await controller.remove(controller.teams.single);
      expect(fake.recorder.countOf('anonymizeDelete'), 2);
      controller.dispose();
    });

    test(
      'the in-flight guard is per team: another team can be removed meanwhile',
      () async {
        final bears = _team('t1', 'Bears');
        final lions = _team('t2', 'Lions');
        final fake = _GatedFake(teams: [bears, lions])
          ..gate = Completer<void>();
        final controller = TeamsController(fake, 'l1');
        await controller.load();

        final first = controller.remove(bears);
        final other = await controller.remove(lions);

        expect(other, isA<Ok<void>>());
        expect(fake.starts, 2);
        fake.gate!.complete();
        expect(await first, isA<Ok<void>>());
        controller.dispose();
      },
    );
  });
}
