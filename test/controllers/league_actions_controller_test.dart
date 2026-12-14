import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/league_actions_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';

import '../fakes/fake_league_service.dart';
import '../fakes/fake_supabase_helpers.dart';

League _league(String id, LeagueStatus status) => League(
  id: id,
  userId: 'user-1',
  name: 'Cup $id',
  seasonName: '2027',
  status: status,
  startDate: DateTime.utc(2027, 4, 1),
  isPublic: false,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
  version: 1,
);

/// [FakeLeagueService] whose delete and archive wait on a per-id [Completer] when one is set, so a
/// test can observe the in-flight state.
class _GatedLeagueService extends FakeLeagueService {
  final Map<String, Completer<Result<void>>> gates = {};

  /// Records the call and waits for the gate of [id]; without a gate the super method runs.
  Future<Result<void>> _gated(
    String method,
    String id,
    Future<Result<void>> Function() call,
  ) {
    final gate = gates[id];
    if (gate == null) return call();
    recorder.record(method, [id]);
    return gate.future;
  }

  @override
  Future<Result<void>> delete(String leagueId) =>
      _gated('delete', leagueId, () => super.delete(leagueId));

  @override
  Future<Result<void>> archive(String leagueId, int expectedVersion) => _gated(
    'archive',
    leagueId,
    () => super.archive(leagueId, expectedVersion),
  );
}

void main() {
  const rules = LeagueRules(FeatureFlags.allOn());

  group('delete', () {
    test('PLANNED league is deleted and returns Ok', () async {
      final leagues = FakeLeagueService(
        leagues: [_league('league-1', LeagueStatus.planned)],
      );
      final controller = LeagueActionsController(leagues, rules);

      final result = await controller.delete('league-1', LeagueStatus.planned);

      expect(result, isA<Ok<void>>());
      expect(leagues.recorder.countOf('delete'), 1);
      expect(leagues.leagues, isEmpty);
    });

    test('STARTED and FINISHED are Conflict without a service call', () async {
      final leagues = FakeLeagueService(
        leagues: [
          _league('league-1', LeagueStatus.started),
          _league('league-2', LeagueStatus.finished),
        ],
      );
      final controller = LeagueActionsController(leagues, rules);

      final started = await controller.delete('league-1', LeagueStatus.started);
      final finished = await controller.delete(
        'league-2',
        LeagueStatus.finished,
      );

      expect(
        (started as Err<void>).error,
        isA<Conflict>().having(
          (c) => c.kind,
          'kind',
          ConflictKind.leagueStateForbidsDelete,
        ),
      );
      expect(finished, isA<Err<void>>());
      expect(leagues.recorder.countOf('delete'), 0);
      expect(controller.busyIds, isEmpty);
    });

    test('service error is passed through and the id is released', () async {
      final leagues = FakeLeagueService(
        leagues: [_league('league-1', LeagueStatus.planned)],
      )..deleteError = const Network();
      final controller = LeagueActionsController(leagues, rules);

      final result = await controller.delete('league-1', LeagueStatus.planned);

      expect((result as Err<void>).error, isA<Network>());
      expect(controller.busyIds, isEmpty);
    });

    test('a thrown exception becomes Unknown and releases the id', () async {
      final leagues = _ThrowingLeagueService();
      final controller = LeagueActionsController(leagues, rules);

      final result = await controller.delete('league-1', LeagueStatus.planned);

      expect((result as Err<void>).error, isA<Unknown>());
      expect(controller.busyIds, isEmpty);
    });
  });

  group('archive', () {
    test('STARTED league is archived and returns Ok', () async {
      final leagues = FakeLeagueService(
        leagues: [_league('league-1', LeagueStatus.started)],
      );
      final controller = LeagueActionsController(leagues, rules);

      final result = await controller.archive(
        'league-1',
        LeagueStatus.started,
        1,
      );

      expect(result, isA<Ok<void>>());
      expect(leagues.recorder.countOf('archive'), 1);
      expect(leagues.leagues.single.archivedAt, isNotNull);
    });

    test('PLANNED is Conflict without a service call', () async {
      final leagues = FakeLeagueService(
        leagues: [_league('league-1', LeagueStatus.planned)],
      );
      final controller = LeagueActionsController(leagues, rules);

      final result = await controller.archive(
        'league-1',
        LeagueStatus.planned,
        1,
      );

      expect(
        (result as Err<void>).error,
        isA<Conflict>().having(
          (c) => c.kind,
          'kind',
          ConflictKind.leagueStateForbidsArchive,
        ),
      );
      expect(leagues.recorder.countOf('archive'), 0);
    });

    test('service error is passed through', () async {
      final leagues = FakeLeagueService()..archiveError = const Forbidden();
      final controller = LeagueActionsController(leagues, rules);

      final result = await controller.archive(
        'league-1',
        LeagueStatus.started,
        1,
      );

      expect((result as Err<void>).error, isA<Forbidden>());
      expect(controller.busyIds, isEmpty);
    });
  });

  group('in-flight tracking', () {
    test(
      'busyIds holds the id while the request runs, then releases it',
      () async {
        final leagues = _GatedLeagueService()
          ..leagues.add(_league('league-1', LeagueStatus.planned));
        final gate = Completer<Result<void>>();
        leagues.gates['league-1'] = gate;
        final controller = LeagueActionsController(leagues, rules);
        var notifications = 0;
        controller.addListener(() => notifications++);

        final pending = controller.delete('league-1', LeagueStatus.planned);

        expect(controller.busyIds, {'league-1'});
        expect(notifications, 1);
        gate.complete(okVoid());
        expect(await pending, isA<Ok<void>>());
        expect(controller.busyIds, isEmpty);
        expect(notifications, 2);
      },
    );

    test(
      'a second call for the same id returns at once with no service call',
      () async {
        final leagues = _GatedLeagueService()
          ..leagues.add(_league('league-1', LeagueStatus.planned));
        leagues.gates['league-1'] = Completer<Result<void>>();
        final controller = LeagueActionsController(leagues, rules);

        final first = controller.delete('league-1', LeagueStatus.planned);
        final second = await controller.archive(
          'league-1',
          LeagueStatus.planned,
          1,
        );
        final third = await controller.delete('league-1', LeagueStatus.planned);

        // The archive above is refused by the rules (PLANNED) before the busy check, and the third
        // call is the duplicate: only the first delete reaches the service.
        expect(second, isA<Err<void>>());
        expect(third, isA<Err<void>>());
        expect(leagues.recorder.countOf('delete'), 1);
        expect(leagues.recorder.countOf('archive'), 0);
        leagues.gates['league-1']!.complete(okVoid());
        await first;
      },
    );

    test('different ids run in parallel', () async {
      final leagues = _GatedLeagueService()
        ..leagues.addAll([
          _league('league-1', LeagueStatus.started),
          _league('league-2', LeagueStatus.finished),
        ]);
      leagues.gates['league-1'] = Completer<Result<void>>();
      leagues.gates['league-2'] = Completer<Result<void>>();
      final controller = LeagueActionsController(leagues, rules);

      final one = controller.archive('league-1', LeagueStatus.started, 1);
      final two = controller.archive('league-2', LeagueStatus.finished, 1);

      expect(controller.busyIds, {'league-1', 'league-2'});
      expect(leagues.recorder.countOf('archive'), 2);
      leagues.gates['league-1']!.complete(okVoid());
      leagues.gates['league-2']!.complete(okVoid());
      await Future.wait([one, two]);
      expect(controller.busyIds, isEmpty);
    });

    test('busyIds is a read-only view', () {
      final controller = LeagueActionsController(FakeLeagueService(), rules);

      expect(() => controller.busyIds.add('league-1'), throwsUnsupportedError);
    });
  });

  test('no notification after dispose and the result still arrives', () async {
    final leagues = _GatedLeagueService()
      ..leagues.add(_league('league-1', LeagueStatus.planned));
    final gate = Completer<Result<void>>();
    leagues.gates['league-1'] = gate;
    final controller = LeagueActionsController(leagues, rules);
    var notifications = 0;
    controller.addListener(() => notifications++);

    final pending = controller.delete('league-1', LeagueStatus.planned);
    expect(notifications, 1);
    controller.dispose();
    gate.complete(okVoid());

    expect(await pending, isA<Ok<void>>());
    expect(notifications, 1);
  });
}

/// Every call throws, so the controller must turn the exception into [Unknown].
class _ThrowingLeagueService extends FakeLeagueService {
  @override
  Future<Result<void>> delete(String leagueId) async {
    throw StateError('boom');
  }
}
