import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/connectivity_controller.dart';
import 'package:game_grid/controllers/dashboard_controller.dart';
import 'package:game_grid/controllers/league_detail_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/services/connectivity_probe.dart';

import 'package:game_grid/models/league.dart';

import '../fakes/fake_league_service.dart';

League _league(String id) {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: id,
    userId: 'user-1',
    name: 'Spring',
    seasonName: '2027',
    status: LeagueStatus.planned,
    startDate: DateTime.utc(2027, 3, 1, 18),
    isPublic: false,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

/// Probe whose answer the test sets directly.
class SwitchProbe implements ConnectivityProbe {
  bool online = true;

  @override
  Future<bool> isOnline() async => online;
}

void main() {
  late FakeLeagueService leagues;
  late SwitchProbe probe;
  late ConnectivityController connectivity;

  setUp(() {
    leagues = FakeLeagueService();
    probe = SwitchProbe();
    connectivity = ConnectivityController(probe);
  });

  tearDown(() => connectivity.dispose());

  /// Goes offline and back online, as the periodic probe would see it.
  Future<void> dropAndRestore() async {
    probe.online = false;
    await connectivity.check();
    probe.online = true;
    await connectivity.check();
  }

  test(
    'the dashboard refreshes silently when the connection comes back',
    () async {
      final dashboard = DashboardController(
        leagues,
        connectivity: connectivity,
      );
      addTearDown(dashboard.dispose);
      await dashboard.load();
      expect(leagues.recorder.countOf('listMine'), 1);

      await dropAndRestore();
      await Future<void>.delayed(Duration.zero);

      expect(leagues.recorder.countOf('listMine'), 2);
      expect(dashboard.state, ViewState.ready);
      expect(dashboard.hasLoaded, isTrue);
    },
  );

  test('the dashboard loads on reconnect when the first load failed', () async {
    leagues.listMineError = const Network();
    final dashboard = DashboardController(leagues, connectivity: connectivity);
    addTearDown(dashboard.dispose);
    await dashboard.load();
    expect(dashboard.state, ViewState.error);

    leagues.listMineError = null;
    await dropAndRestore();
    await Future<void>.delayed(Duration.zero);

    expect(dashboard.state, ViewState.ready);
    expect(dashboard.hasLoaded, isTrue);
  });

  test(
    'the league detail reloads silently when the connection comes back',
    () async {
      final league = _league('l1');
      leagues.leagues.add(league);
      final detail = LeagueDetailController(
        leagues,
        league.id,
        connectivity: connectivity,
      );
      addTearDown(detail.dispose);
      await detail.load();
      expect(leagues.recorder.countOf('getMine'), 1);

      await dropAndRestore();
      await Future<void>.delayed(Duration.zero);

      expect(leagues.recorder.countOf('getMine'), 2);
      expect(detail.league?.id, league.id);
    },
  );

  test('no reload after the controller is disposed', () async {
    final dashboard = DashboardController(leagues, connectivity: connectivity);
    await dashboard.load();
    dashboard.dispose();

    await dropAndRestore();
    await Future<void>.delayed(Duration.zero);

    expect(leagues.recorder.countOf('listMine'), 1);
  });
}
