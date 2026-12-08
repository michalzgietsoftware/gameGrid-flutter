import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/league_detail_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';

import '../fakes/fake_league_service.dart';

League _league(String id, {String name = 'League', String userId = 'user-1'}) {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: id,
    userId: userId,
    name: name,
    seasonName: '2027',
    status: LeagueStatus.planned,
    startDate: DateTime.utc(2027, 3, 1, 18),
    isPublic: false,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

/// [FakeLeagueService] whose [getMine] waits for [gate] when one is set.
class _GatedLeagueService extends FakeLeagueService {
  _GatedLeagueService({super.leagues});

  Completer<Result<League>>? gate;

  @override
  Future<Result<League>> getMine(String leagueId) {
    final pending = gate;
    if (pending == null) return super.getMine(leagueId);
    recorder.record('getMine', [leagueId]);
    return pending.future;
  }
}

void main() {
  group('LeagueDetailController', () {
    test('load fetches the owner league and ends ready', () async {
      final fake = FakeLeagueService(
        leagues: [_league('l1', name: 'Summer Cup')],
      );
      final controller = LeagueDetailController(fake, 'l1');

      expect(controller.league, isNull);
      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.league?.name, 'Summer Cup');
      expect(controller.error, isNull);
      expect(fake.recorder.calls.single.args, ['l1']);
      controller.dispose();
    });

    test('load shows the loading state while the fetch runs', () async {
      final fake = _GatedLeagueService(leagues: [_league('l1')])
        ..gate = Completer<Result<League>>();
      final controller = LeagueDetailController(fake, 'l1');

      final pending = controller.load();
      expect(controller.state, ViewState.loading);

      fake.gate!.complete(Ok(_league('l1')));
      await pending;
      expect(controller.state, ViewState.ready);
      controller.dispose();
    });

    test('unknown id is NotFound and clears the league', () async {
      final controller = LeagueDetailController(FakeLeagueService(), 'nope');

      await controller.load();

      expect(controller.state, ViewState.error);
      expect(controller.error, isA<NotFound>());
      expect(controller.league, isNull);
      controller.dispose();
    });

    test(
      "another user's league is NotFound, the same as an unknown id",
      () async {
        final fake = FakeLeagueService(
          leagues: [_league('theirs', userId: 'user-2')],
        );
        final controller = LeagueDetailController(fake, 'theirs');

        await controller.load();

        expect(controller.state, ViewState.error);
        expect(controller.error, isA<NotFound>());
        expect(controller.league, isNull);
        controller.dispose();
      },
    );

    test('other errors keep their AppError', () async {
      final fake = FakeLeagueService(leagues: [_league('l1')])
        ..getMineError = const Network();
      final controller = LeagueDetailController(fake, 'l1');

      await controller.load();

      expect(controller.state, ViewState.error);
      expect(controller.error, isA<Network>());
      controller.dispose();
    });

    test('retry after an error loads the league', () async {
      final fake = FakeLeagueService(leagues: [_league('l1')])
        ..getMineError = const Network();
      final controller = LeagueDetailController(fake, 'l1');
      await controller.load();
      expect(controller.state, ViewState.error);

      fake.getMineError = null;
      await controller.load();

      expect(controller.state, ViewState.ready);
      expect(controller.league?.id, 'l1');
      controller.dispose();
    });

    test('reload keeps the league on screen and skips loading', () async {
      final fake = _GatedLeagueService(leagues: [_league('l1', name: 'Old')]);
      final controller = LeagueDetailController(fake, 'l1');
      await controller.load();
      final states = <ViewState>[];
      controller.addListener(() => states.add(controller.state));

      fake.gate = Completer<Result<League>>();
      final pending = controller.reload();

      expect(controller.state, ViewState.ready);
      expect(controller.league?.name, 'Old');
      expect(states, isEmpty);

      fake.gate!.complete(Ok(_league('l1', name: 'New')));
      await pending;
      expect(controller.state, ViewState.ready);
      expect(controller.league?.name, 'New');
      controller.dispose();
    });

    test('failed reload keeps the loaded league and the ready state', () async {
      final fake = FakeLeagueService(leagues: [_league('l1', name: 'Kept')]);
      final controller = LeagueDetailController(fake, 'l1');
      await controller.load();

      fake.getMineError = const Network();
      await controller.reload();

      expect(controller.state, ViewState.ready);
      expect(controller.error, isNull);
      expect(controller.league?.name, 'Kept');
      expect(controller.refreshError, isA<Network>());

      fake.getMineError = null;
      await controller.reload();
      expect(controller.refreshError, isNull);
      controller.dispose();
    });

    test(
      'reload that finds the league gone clears it and shows NotFound',
      () async {
        final fake = FakeLeagueService(leagues: [_league('l1')]);
        final controller = LeagueDetailController(fake, 'l1');
        await controller.load();

        fake.getMineError = const NotFound();
        await controller.reload();

        expect(controller.state, ViewState.error);
        expect(controller.error, isA<NotFound>());
        expect(controller.league, isNull);
        controller.dispose();
      },
    );

    test('reload without a loaded league fails like a load', () async {
      final fake = FakeLeagueService(leagues: [_league('l1')])
        ..getMineError = const Network();
      final controller = LeagueDetailController(fake, 'l1');

      await controller.reload();

      expect(controller.state, ViewState.error);
      expect(controller.error, isA<Network>());
      expect(controller.league, isNull);
      controller.dispose();
    });

    test('no notification after dispose during an in-flight load', () async {
      final fake = _GatedLeagueService(leagues: [_league('l1')])
        ..gate = Completer<Result<League>>();
      final controller = LeagueDetailController(fake, 'l1');
      var notified = 0;

      final pending = controller.load();
      controller.addListener(() => notified++);
      final before = notified;
      controller.dispose();

      fake.gate!.complete(Ok(_league('l1')));
      await expectLater(pending, completes);
      expect(notified, before);
    });
  });

  group('replaceLeague (S87)', () {
    test(
      'replaces the loaded league and notifies, with no loading state',
      () async {
        final leagues = FakeLeagueService(leagues: [_league('league-1')]);
        final controller = LeagueDetailController(leagues, 'league-1');
        await controller.load();
        final states = <ViewState>[];
        controller.addListener(() => states.add(controller.state));

        controller.replaceLeague(_league('league-1').copyWith(isPublic: true));

        expect(controller.league!.isPublic, isTrue);
        expect(controller.state, ViewState.ready);
        expect(states, [ViewState.ready]);
      },
    );

    test('does nothing when no league is loaded', () {
      final controller = LeagueDetailController(
        FakeLeagueService(),
        'league-1',
      );
      var notified = 0;
      controller.addListener(() => notified++);

      controller.replaceLeague(_league('league-1'));

      expect(controller.league, isNull);
      expect(notified, 0);
    });
  });
}
