import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/schedule_options.dart';
import 'package:game_grid/services/schedule_service.dart';

import '../fakes/fake_schedule_service.dart';

final _options = ScheduleOptions(
  startDay: DateTime(2027, 1, 2),
  endDay: DateTime(2027, 12, 31),
  slotMinutes: 60,
);

/// A service whose call throws instead of returning a [Result].
class _ThrowingScheduleService implements ScheduleService {
  @override
  Future<Result<int>> generate(
    String leagueId, {
    required ScheduleOptions options,
  }) async => throw StateError('boom');
}

void main() {
  late FakeScheduleService service;
  late ScheduleController controller;
  late int notifications;

  setUp(() {
    service = FakeScheduleService();
    controller = ScheduleController(service);
    notifications = 0;
    controller.addListener(() => notifications++);
  });

  tearDown(() => controller.dispose());

  test('starts idle with no error and no last count', () {
    expect(controller.isGenerating, isFalse);
    expect(controller.error, isNull);
    expect(controller.lastCreated, isNull);
  });

  test(
    'success stores the match count and notifies twice (busy on, then off)',
    () async {
      service.matchesCreated = 30;

      final result = await controller.generate('league-1', _options);

      expect((result as Ok<int>).value, 30);
      expect(controller.lastCreated, 30);
      expect(controller.error, isNull);
      expect(controller.isGenerating, isFalse);
      expect(notifications, 2);
      expect(service.recorder.countOf('generate'), 1);
      expect(service.recorder.calls.single.args, ['league-1', _options]);
      expect(service.lastOptions, _options);
    },
  );

  test('isGenerating is true while the call is in flight', () async {
    service.gate = Completer<void>();
    var busyDuringCall = false;
    controller.addListener(() {
      if (controller.isGenerating) busyDuringCall = true;
    });

    final pending = controller.generate('league-1', _options);
    expect(controller.isGenerating, isTrue);

    service.gate!.complete();
    await pending;

    expect(busyDuringCall, isTrue);
    expect(controller.isGenerating, isFalse);
  });

  test('a second call while busy is refused without a service call', () async {
    service.gate = Completer<void>();

    final first = controller.generate('league-1', _options);
    final second = await controller.generate('league-1', _options);

    expect(
      (second as Err<int>).error,
      isA<Conflict>().having(
        (c) => c.kind,
        'kind',
        ConflictKind.businessRuleViolation,
      ),
    );
    expect(service.recorder.countOf('generate'), 1);

    service.gate!.complete();
    expect((await first as Ok<int>).value, 0);
    expect(controller.isGenerating, isFalse);
  });

  test('a call is allowed again after the previous one finished', () async {
    await controller.generate('league-1', _options);
    await controller.generate('league-1', _options);

    expect(service.recorder.countOf('generate'), 2);
  });

  for (final kind in [
    ConflictKind.notEnoughTeams,
    ConflictKind.tooManyTeams,
    ConflictKind.scheduleAlreadyStarted,
    ConflictKind.scheduleWindowInvalid,
  ]) {
    test(
      'a ${kind.name} conflict sets the error and keeps lastCreated',
      () async {
        service.matchesCreated = 12;
        await controller.generate('league-1', _options);
        service.matchesCreated = 0;
        service.error = Conflict(kind);

        final result = await controller.generate('league-1', _options);

        expect((result as Err<int>).error, isA<Conflict>());
        expect((controller.error as Conflict).kind, kind);
        expect(controller.lastCreated, 12);
        expect(controller.isGenerating, isFalse);
      },
    );
  }

  test('a success after a failure clears the error', () async {
    service.error = const Forbidden();
    await controller.generate('league-1', _options);
    expect(controller.error, isA<Forbidden>());

    service.error = null;
    service.matchesCreated = 12;
    await controller.generate('league-1', _options);

    expect(controller.error, isNull);
    expect(controller.lastCreated, 12);
  });

  test(
    'a service that throws becomes Unknown and clears the busy flag',
    () async {
      final throwing = ScheduleController(_ThrowingScheduleService());
      addTearDown(throwing.dispose);

      final result = await throwing.generate('league-1', _options);

      expect((result as Err<int>).error, isA<Unknown>());
      expect(throwing.error, isA<Unknown>());
      expect(throwing.isGenerating, isFalse);
    },
  );

  test('a call finishing after dispose does not notify or throw', () async {
    service.gate = Completer<void>();
    service.matchesCreated = 6;
    final disposable = ScheduleController(service);
    var notified = 0;
    disposable.addListener(() => notified++);

    final pending = disposable.generate('league-1', _options);
    final before = notified;
    disposable.dispose();
    service.gate!.complete();

    final result = await pending;

    expect((result as Ok<int>).value, 6);
    expect(notified, before);
  });
}
