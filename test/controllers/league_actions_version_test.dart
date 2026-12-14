import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/dashboard_controller.dart';
import 'package:game_grid/controllers/league_actions_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';

import '../fakes/fake_league_service.dart';

League _league({required LeagueStatus status, required int version}) => League(
  id: 'league-1',
  userId: 'user-1',
  name: 'Cup',
  seasonName: '2027',
  status: status,
  startDate: DateTime.utc(2027, 4, 1),
  isPublic: false,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
  version: version,
);

void main() {
  const rules = LeagueRules(FeatureFlags.allOn());

  group('archive with a stale version (S24)', () {
    test('is Conflict(versionMismatch) and writes nothing', () async {
      final leagues = FakeLeagueService(
        leagues: [_league(status: LeagueStatus.started, version: 3)],
      );
      final controller = LeagueActionsController(leagues, rules);

      final result = await controller.archive(
        'league-1',
        LeagueStatus.started,
        2,
      );

      expect(
        (result as Err<void>).error,
        isA<Conflict>().having(
          (c) => c.kind,
          'kind',
          ConflictKind.versionMismatch,
        ),
      );
      expect(leagues.leagues.single.archivedAt, isNull);
      expect(leagues.leagues.single.version, 3);
      expect(controller.busyIds, isEmpty);
    });

    test('calls onVersionMismatch once', () async {
      var calls = 0;
      final leagues = FakeLeagueService(
        leagues: [_league(status: LeagueStatus.started, version: 3)],
      );
      final controller = LeagueActionsController(
        leagues,
        rules,
        onVersionMismatch: () => calls++,
      );

      await controller.archive('league-1', LeagueStatus.started, 2);

      expect(calls, 1);
    });

    test('the dashboard list is reloaded through the hook', () async {
      final leagues = FakeLeagueService(
        leagues: [_league(status: LeagueStatus.started, version: 3)],
      );
      final dashboard = DashboardController(leagues);
      addTearDown(dashboard.dispose);
      await dashboard.load();
      final controller = LeagueActionsController(
        leagues,
        rules,
        onVersionMismatch: () => dashboard.refresh(),
      );

      await controller.archive('league-1', LeagueStatus.started, 2);

      expect(leagues.recorder.countOf('listMine'), 2);
    });

    test('the current version archives and does not call the hook', () async {
      var calls = 0;
      final leagues = FakeLeagueService(
        leagues: [_league(status: LeagueStatus.started, version: 3)],
      );
      final controller = LeagueActionsController(
        leagues,
        rules,
        onVersionMismatch: () => calls++,
      );

      final result = await controller.archive(
        'league-1',
        LeagueStatus.started,
        3,
      );

      expect(result, isA<Ok<void>>());
      expect(leagues.leagues.single.archivedAt, isNotNull);
      expect(leagues.leagues.single.version, 4);
      expect(calls, 0);
    });

    test('other errors do not call the hook', () async {
      var calls = 0;
      final leagues = FakeLeagueService(
        leagues: [_league(status: LeagueStatus.started, version: 3)],
      )..archiveError = const Network();
      final controller = LeagueActionsController(
        leagues,
        rules,
        onVersionMismatch: () => calls++,
      );

      await controller.archive('league-1', LeagueStatus.started, 3);

      expect(calls, 0);
    });
  });
}
