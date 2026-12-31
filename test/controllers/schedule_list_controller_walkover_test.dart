import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_list_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';

import '../fakes/fake_match_service.dart';

Match _match() => Match(
  id: 'm-1',
  scheduledAt: DateTime.utc(2026, 12, 7, 10),
  status: MatchStatus.scheduled,
  homeTeam: const MatchTeam(id: 't-1', name: 'Red Hawks'),
  awayTeam: const MatchTeam(id: 't-2', name: 'Blue Foxes'),
);

/// `ScheduleListController.recordWalkover` (S160): the service call, the answers passed through, one call at a time.
void main() {
  test(
    'records the walkover through the service and returns the match',
    () async {
      final service = FakeMatchService(matches: [_match()]);
      final controller = ScheduleListController(service, 'league-1');

      final result = await controller.recordWalkover('m-1', 't-2');

      final match = (result as Ok<Match>).value;
      expect(match.walkover, isTrue);
      expect(match.status, MatchStatus.finished);
      expect(match.homeScore, 0);
      expect(match.awayScore, 3);
      expect(service.recorder.calls.single.method, 'recordWalkover');
      expect(service.recorder.calls.single.args, ['m-1', 't-2']);
    },
  );

  test('a refusal of the service is returned unchanged', () async {
    final service = FakeMatchService()
      ..walkoverResult = const Err(Conflict(ConflictKind.matchAlreadyStarted));
    final controller = ScheduleListController(service, 'league-1');

    final result = await controller.recordWalkover('m-1', 't-1');

    expect(
      ((result as Err<Match>).error as Conflict).kind,
      ConflictKind.matchAlreadyStarted,
    );
  });

  test(
    'a second call while one is in flight is refused without a service call',
    () async {
      final held = Completer<Result<Match>>();
      final slow = _SlowService(held);
      final slowController = ScheduleListController(slow, 'league-1');

      final first = slowController.recordWalkover('m-1', 't-1');
      final second = await slowController.recordWalkover('m-1', 't-1');

      expect(
        ((second as Err<Match>).error as Conflict).kind,
        ConflictKind.businessRuleViolation,
      );
      expect(slow.calls, 1);
      held.complete(Ok(_match()));
      await first;
    },
  );

  test('clearWalkover goes through the service with the reason', () async {
    final service = FakeMatchService(matches: [_match()]);
    final controller = ScheduleListController(service, 'league-1');

    final result = await controller.clearWalkover('m-1', 'wrong team');

    expect((result as Ok<Match>).value.status, MatchStatus.scheduled);
    expect(service.recorder.calls.single.method, 'clearWalkover');
    expect(service.recorder.calls.single.args, ['m-1', 'wrong team']);
  });

  test('a clearWalkover refusal is returned unchanged', () async {
    final service = FakeMatchService()
      ..clearWalkoverResult = const Err(
        Conflict(ConflictKind.walkoverNextMatchAssigned),
      );
    final controller = ScheduleListController(service, 'league-1');

    final result = await controller.clearWalkover('m-1', 'x');

    expect(
      ((result as Err<Match>).error as Conflict).kind,
      ConflictKind.walkoverNextMatchAssigned,
    );
  });

  test('a clear while a walkover call is in flight is refused', () async {
    final held = Completer<Result<Match>>();
    final slow = _SlowService(held);
    final controller = ScheduleListController(slow, 'league-1');

    final first = controller.recordWalkover('m-1', 't-1');
    final second = await controller.clearWalkover('m-1', 'x');

    expect(
      ((second as Err<Match>).error as Conflict).kind,
      ConflictKind.businessRuleViolation,
    );
    held.complete(Ok(_match()));
    await first;
  });

  test(
    'setsToWin returns the service answer, an exception is Unknown',
    () async {
      final service = FakeMatchService()..setsToWinResult = const Ok<int>(2);
      expect(
        (await ScheduleListController(service, 'l').setsToWin('m-1')),
        isA<Ok<int>>().having((r) => r.value, 'value', 2),
      );
      expect(service.recorder.calls.single.args, ['m-1']);
      final thrown = await ScheduleListController(
        _ThrowingService(),
        'l',
      ).setsToWin('m-1');
      expect((thrown as Err<int>).error, isA<Unknown>());
    },
  );

  test('an exception of the service is Unknown', () async {
    final controller = ScheduleListController(_ThrowingService(), 'league-1');

    final result = await controller.recordWalkover('m-1', 't-1');

    expect((result as Err<Match>).error, isA<Unknown>());
  });
}

class _SlowService extends FakeMatchService {
  _SlowService(this._held);

  final Completer<Result<Match>> _held;
  int calls = 0;

  @override
  Future<Result<Match>> recordWalkover(String matchId, String winnerTeamId) {
    calls++;
    return _held.future;
  }
}

class _ThrowingService extends FakeMatchService {
  @override
  Future<Result<int>> setsToWin(String matchId) => throw StateError('boom');

  @override
  Future<Result<Match>> recordWalkover(String matchId, String winnerTeamId) =>
      throw StateError('boom');
}
