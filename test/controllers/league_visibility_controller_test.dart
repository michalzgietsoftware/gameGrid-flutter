import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/league_visibility_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';

import '../fakes/fake_league_service.dart';

League _league(String id, {bool isPublic = false}) {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: id,
    userId: 'user-1',
    name: 'Cup $id',
    seasonName: '2027',
    status: LeagueStatus.planned,
    startDate: DateTime.utc(2027, 4, 1, 18),
    isPublic: isPublic,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

void main() {
  group('LeagueVisibilityController.setPublic', () {
    test('makes the league public and returns the updated league', () async {
      final leagues = FakeLeagueService(leagues: [_league('league-1')]);
      final controller = LeagueVisibilityController(leagues);

      final result = await controller.setPublic('league-1', true);

      expect((result as Ok<League>).value.isPublic, isTrue);
      expect(leagues.recorder.countOf('setPublic'), 1);
      expect(leagues.leagues.single.isPublic, isTrue);
    });

    test('makes the league private again', () async {
      final leagues = FakeLeagueService(
        leagues: [_league('league-1', isPublic: true)],
      );
      final controller = LeagueVisibilityController(leagues);

      final result = await controller.setPublic('league-1', false);

      expect((result as Ok<League>).value.isPublic, isFalse);
    });

    test('service error is passed through and the flag is unchanged', () async {
      final leagues = FakeLeagueService(leagues: [_league('league-1')])
        ..setPublicError = const Forbidden();
      final controller = LeagueVisibilityController(leagues);

      final result = await controller.setPublic('league-1', true);

      expect((result as Err<League>).error, isA<Forbidden>());
      expect(leagues.leagues.single.isPublic, isFalse);
    });

    test('an unknown or other user league is NotFound', () async {
      final leagues = FakeLeagueService(leagues: [_league('league-1')]);
      final controller = LeagueVisibilityController(leagues);

      final result = await controller.setPublic('missing', true);

      expect((result as Err<League>).error, isA<NotFound>());
    });

    test(
      'a thrown error becomes Unknown and the id is no longer busy',
      () async {
        final leagues = _ThrowingLeagueService();
        final controller = LeagueVisibilityController(leagues);

        final result = await controller.setPublic('league-1', true);

        expect((result as Err<League>).error, isA<Unknown>());
        expect(controller.busyIds, isEmpty);
      },
    );

    test(
      'busyIds holds the id in flight and notifies on start and end',
      () async {
        final leagues = FakeLeagueService(leagues: [_league('league-1')])
          ..setPublicGate = Completer<void>();
        final controller = LeagueVisibilityController(leagues);
        var notified = 0;
        controller.addListener(() => notified++);

        final pending = controller.setPublic('league-1', true);
        expect(controller.busyIds, {'league-1'});
        expect(notified, 1);

        leagues.setPublicGate!.complete();
        await pending;
        expect(controller.busyIds, isEmpty);
        expect(notified, 2);
      },
    );

    test(
      'a second call for a busy id returns at once with no service call',
      () async {
        final leagues = FakeLeagueService(leagues: [_league('league-1')])
          ..setPublicGate = Completer<void>();
        final controller = LeagueVisibilityController(leagues);

        final first = controller.setPublic('league-1', true);
        final second = await controller.setPublic('league-1', false);

        expect((second as Err<League>).error, isA<Conflict>());
        expect(leagues.recorder.countOf('setPublic'), 1);

        leagues.setPublicGate!.complete();
        await first;
      },
    );

    test('different ids run in parallel', () async {
      final leagues = FakeLeagueService(
        leagues: [_league('league-1'), _league('league-2')],
      )..setPublicGate = Completer<void>();
      final controller = LeagueVisibilityController(leagues);

      final a = controller.setPublic('league-1', true);
      final b = controller.setPublic('league-2', true);
      expect(controller.busyIds, {'league-1', 'league-2'});

      leagues.setPublicGate!.complete();
      await Future.wait([a, b]);
      expect(leagues.recorder.countOf('setPublic'), 2);
    });

    test('busyIds is read-only', () {
      final controller = LeagueVisibilityController(FakeLeagueService());

      expect(() => controller.busyIds.add('x'), throwsUnsupportedError);
    });

    test('no notification after dispose', () async {
      final leagues = FakeLeagueService(leagues: [_league('league-1')])
        ..setPublicGate = Completer<void>();
      final controller = LeagueVisibilityController(leagues);
      var notified = 0;
      controller.addListener(() => notified++);

      final pending = controller.setPublic('league-1', true);
      final before = notified;
      controller.dispose();
      leagues.setPublicGate!.complete();

      await expectLater(pending, completes);
      expect(notified, before);
    });
  });
}

class _ThrowingLeagueService extends FakeLeagueService {
  @override
  Future<Result<League>> setPublic(String leagueId, bool isPublic) async {
    throw StateError('socket closed');
  }
}
