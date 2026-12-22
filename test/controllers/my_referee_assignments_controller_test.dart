import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/my_referee_assignments_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/models/my_referee_assignment.dart';

import '../fakes/fake_match_referee_service.dart';

MyRefereeAssignment _match(
  String id, {
  RefereeStatus status = RefereeStatus.pending,
  DateTime? at,
}) => MyRefereeAssignment(
  matchId: id,
  leagueName: 'Spring Cup',
  seasonName: '2027',
  homeTeamName: 'Blue',
  awayTeamName: 'Red',
  scheduledAt: at ?? DateTime.utc(2027, 1, 10, 17),
  status: status,
);

void main() {
  test('load splits the rows into pending and confirmed', () async {
    final service = FakeMatchRefereeService()
      ..myRows = [
        _match('m1'),
        _match('m2', status: RefereeStatus.confirmed),
        _match('m3'),
      ];
    final c = MyRefereeAssignmentsController(service);
    await c.load();
    expect(c.state, ViewState.ready);
    expect(c.pending.map((m) => m.matchId), ['m1', 'm3']);
    expect(c.confirmed.map((m) => m.matchId), ['m2']);
  });

  test('the lists are read-only copies', () async {
    final service = FakeMatchRefereeService()..myRows = [_match('m1')];
    final c = MyRefereeAssignmentsController(service);
    await c.load();
    expect(() => c.pending.clear(), throwsUnsupportedError);
  });

  test('a load error is the controller error for the retry', () async {
    final service = FakeMatchRefereeService()
      ..myAssignmentsError = const Network();
    final c = MyRefereeAssignmentsController(service);
    await c.load();
    expect(c.state, ViewState.error);
    expect(c.error, const Network());
  });

  test('confirm answers accept and then reads the list again', () async {
    final service = FakeMatchRefereeService()..myRows = [_match('m1')];
    final c = MyRefereeAssignmentsController(service);
    await c.load();

    final result = await c.confirm('m1');
    expect(result, isA<Ok<void>>());
    expect(service.recorder.countOf('respond'), 1);
    expect(_lastRespondArgs(service), ['m1', true]);
    expect(service.recorder.countOf('myAssignments'), 2);
    expect(c.pending, isEmpty);
    expect(c.confirmed.single.matchId, 'm1');
    expect(c.isBusy('m1'), isFalse);
  });

  test('decline removes a pending match from the list', () async {
    final service = FakeMatchRefereeService()..myRows = [_match('m1')];
    final c = MyRefereeAssignmentsController(service);
    await c.load();
    expect(await c.decline('m1'), isA<Ok<void>>());
    expect(_lastRespondArgs(service), ['m1', false]);
    expect(c.pending, isEmpty);
    expect(c.confirmed, isEmpty);
  });

  test('withdraw from a confirmed match is a decline', () async {
    final service = FakeMatchRefereeService()
      ..myRows = [_match('m1', status: RefereeStatus.confirmed)];
    final c = MyRefereeAssignmentsController(service);
    await c.load();
    expect(await c.decline('m1'), isA<Ok<void>>());
    expect(_lastRespondArgs(service), ['m1', false]);
    expect(c.confirmed, isEmpty);
  });

  test('a failed answer keeps the list and returns the error', () async {
    final service = FakeMatchRefereeService()
      ..myRows = [_match('m1')]
      ..respondError = const Conflict(ConflictKind.matchAlreadyStarted);
    final c = MyRefereeAssignmentsController(service);
    await c.load();

    final result = await c.confirm('m1');
    expect(
      (result as Err<void>).error,
      const Conflict(ConflictKind.matchAlreadyStarted),
    );
    expect(c.pending.single.matchId, 'm1');
    expect(service.recorder.countOf('myAssignments'), 1);
    expect(c.isBusy('m1'), isFalse);
  });

  test(
    'a second answer for the same match in flight is refused without a call',
    () async {
      final service = _SlowRespondService()..myRows = [_match('m1')];
      final c = MyRefereeAssignmentsController(service);
      await c.load();

      final first = c.confirm('m1');
      expect(c.isBusy('m1'), isTrue);
      final second = await c.decline('m1');
      expect(
        (second as Err<void>).error,
        const Conflict(ConflictKind.businessRuleViolation),
      );
      expect(service.recorder.countOf('respond'), 1);

      service.gate.complete();
      expect(await first, isA<Ok<void>>());
    },
  );
}

/// Holds [respond] until the test completes [gate], to observe the in-flight state.
class _SlowRespondService extends FakeMatchRefereeService {
  final gate = Completer<void>();

  @override
  Future<Result<void>> respond(String matchId, {required bool accept}) async {
    recorder.record('respond', [matchId, accept]);
    await gate.future;
    return const Ok<void>(null);
  }
}

List<Object?> _lastRespondArgs(FakeMatchRefereeService service) =>
    service.recorder.calls.lastWhere((call) => call.method == 'respond').args;
