import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/dashboard_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/league_summary.dart';

import '../fakes/fake_league_service.dart';

League _league(
  String id,
  LeagueStatus status, {
  String userId = 'user-1',
  DateTime? archivedAt,
  DateTime? createdAt,
}) {
  final created = createdAt ?? DateTime.utc(2026, 1, 1);
  return League(
    id: id,
    userId: userId,
    name: 'League $id',
    seasonName: '2027',
    status: status,
    startDate: DateTime.utc(2027, 3, 1, 18),
    isPublic: false,
    createdAt: created,
    updatedAt: created,
    version: 1,
    archivedAt: archivedAt,
  );
}

/// [FakeLeagueService] whose [listMine] waits for [gate] when one is set.
class _GatedLeagueService extends FakeLeagueService {
  _GatedLeagueService({super.leagues});

  Completer<Result<GroupedLeagues>>? gate;

  @override
  Future<Result<GroupedLeagues>> listMine() {
    final pending = gate;
    if (pending == null) return super.listMine();
    recorder.record('listMine');
    return pending.future;
  }
}

void main() {
  group('DashboardController', () {
    test(
      'groups the owner leagues by status, newest first inside a group',
      () async {
        final fake = FakeLeagueService(
          leagues: [
            _league(
              'old-planned',
              LeagueStatus.planned,
              createdAt: DateTime.utc(2026, 1, 1),
            ),
            _league(
              'new-planned',
              LeagueStatus.planned,
              createdAt: DateTime.utc(2026, 5, 1),
            ),
            _league('active', LeagueStatus.started),
            _league('done', LeagueStatus.finished),
          ],
        );
        final c = DashboardController(fake);

        await c.load();

        expect(c.state, ViewState.ready);
        expect(c.hasLoaded, isTrue);
        expect(c.groups.planned.map((l) => l.id), [
          'new-planned',
          'old-planned',
        ]);
        expect(c.groups.started.map((l) => l.id), ['active']);
        expect(c.groups.finished.map((l) => l.id), ['done']);
        expect(c.total, 4);
        expect(fake.recorder.countOf('listMine'), 1);
      },
    );

    test('other users and archived leagues are absent', () async {
      final fake = FakeLeagueService(
        leagues: [
          _league('mine', LeagueStatus.planned),
          _league('theirs', LeagueStatus.planned, userId: 'user-2'),
          _league(
            'archived',
            LeagueStatus.finished,
            archivedAt: DateTime.utc(2026, 6, 1),
          ),
        ],
      );
      final c = DashboardController(fake);

      await c.load();

      expect(c.total, 1);
      expect(c.groups.planned.single.id, 'mine');
      expect(c.groups.finished, isEmpty);
    });

    test('no leagues: ready, total 0, hasLoaded true', () async {
      final c = DashboardController(FakeLeagueService());

      await c.load();

      expect(c.state, ViewState.ready);
      expect(c.hasLoaded, isTrue);
      expect(c.total, 0);
    });

    test(
      'error keeps the AppError and no groups; load again is the retry',
      () async {
        final fake = FakeLeagueService(
          leagues: [_league('a', LeagueStatus.planned)],
        )..listMineError = const Network();
        final c = DashboardController(fake);

        await c.load();

        expect(c.state, ViewState.error);
        expect(c.error, isA<Network>());
        expect(c.hasLoaded, isFalse);
        expect(c.total, 0);

        fake.listMineError = null;
        await c.load();

        expect(c.state, ViewState.ready);
        expect(c.error, isNull);
        expect(c.total, 1);
      },
    );

    test(
      'refresh keeps the previous groups and does not enter loading',
      () async {
        final fake = _GatedLeagueService(
          leagues: [_league('a', LeagueStatus.planned)],
        );
        final c = DashboardController(fake);
        await c.load();
        final seen = <ViewState>[];
        c.addListener(() => seen.add(c.state));
        fake.gate = Completer<Result<GroupedLeagues>>();

        final future = c.refresh();

        expect(c.state, ViewState.ready);
        expect(c.total, 1);
        expect(seen, isEmpty);

        fake.leagues.add(_league('b', LeagueStatus.started));
        fake.gate!.complete(
          await FakeLeagueService(leagues: fake.leagues).listMine(),
        );
        await future;

        expect(c.state, ViewState.ready);
        expect(c.total, 2);
        expect(c.groups.started.single.id, 'b');
        expect(seen, [ViewState.ready]);
      },
    );

    test('a failed refresh keeps the groups and exposes the error', () async {
      final fake = FakeLeagueService(
        leagues: [_league('a', LeagueStatus.planned)],
      );
      final c = DashboardController(fake);
      await c.load();

      fake.listMineError = const Forbidden();
      await c.refresh();

      expect(c.state, ViewState.error);
      expect(c.error, isA<Forbidden>());
      expect(c.hasLoaded, isTrue);
      expect(c.total, 1);
    });

    test('a refresh that finishes after dispose does not notify', () async {
      final fake = _GatedLeagueService();
      final c = DashboardController(fake);
      fake.gate = Completer<Result<GroupedLeagues>>();

      final future = c.load();
      c.dispose();
      fake.gate!.complete(Ok(GroupedLeagues.fromList(const [])));

      await expectLater(future, completes);
    });
  });
}
