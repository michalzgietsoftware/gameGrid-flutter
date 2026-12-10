import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/standings_table.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/public/public_league_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

/// The public league page's Standings tab with 30 teams on a phone (S51): the table is the only
/// scrollable of the tab, so dragging it reaches the last row and the header scrolls away. Pull to
/// refresh on the table fetches the standings once.
const _leagueId = 'l1';
const _teamCount = 30;
const _viewHeight = 640.0;

League _league() => League(
  id: _leagueId,
  userId: 'owner',
  name: 'Summer Cup',
  seasonName: 'Season 2027',
  status: LeagueStatus.started,
  startDate: DateTime.utc(2027, 3, 1, 12),
  isPublic: true,
  createdAt: DateTime.utc(2026, 1, 1, 12),
  updatedAt: DateTime.utc(2026, 1, 1, 12),
  version: 1,
);

List<Team> _teams() => [
  for (var i = 1; i <= _teamCount; i++)
    Team(id: 't$i', leagueId: _leagueId, name: 'Team $i'),
];

Future<FakeMatchService> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(360, _viewHeight);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final matches = FakeMatchService(matches: const <Match>[]);
  final deps = testAppDependencies(
    leagues: FakeLeagueService(leagues: [_league()]),
    teams: FakeTeamService(teams: _teams()),
    matches: matches,
  );
  (deps.auth as FakeAuthService).currentUser = null;
  deps.session.start();
  await pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.publicLeaguePath(_leagueId),
    routes: [
      GoRoute(
        path: Routes.publicLeague,
        builder: (context, state) =>
            PublicLeaguePage(leagueId: state.pathParameters['leagueId']!),
      ),
    ],
  );
  await tester.pumpAndSettle();
  return matches;
}

/// Standings fetches: `listByLeague` calls with FINISHED.
int _standingsFetches(FakeMatchService matches) => matches.recorder.calls
    .where(
      (c) => c.method == 'listByLeague' && c.args[1] == MatchStatus.finished,
    )
    .length;

/// A point on the part of the table that is inside the viewport.
Offset _visiblePointOfTable(WidgetTester tester) {
  final rect = tester.getRect(find.byType(StandingsTable));
  final top = rect.top.clamp(0.0, _viewHeight);
  final bottom = rect.bottom.clamp(0.0, _viewHeight);
  return Offset(rect.center.dx, (top + bottom) / 2);
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'dragging the table reaches the last row and the header scrolls away',
    (tester) async {
      await _pump(tester);
      expect(find.byType(StandingsTable), findsOneWidget);
      final lastRow = find.text('Team $_teamCount');
      expect(tester.getTopLeft(lastRow).dy, greaterThan(_viewHeight));
      final tabBarTop = tester.getTopLeft(find.byType(TabBar)).dy;

      for (var i = 0; i < 30; i++) {
        if (tester.getTopLeft(lastRow).dy < _viewHeight) break;
        await tester.dragFrom(
          _visiblePointOfTable(tester),
          const Offset(0, -200),
        );
        await tester.pumpAndSettle();
      }

      expect(tester.getTopLeft(lastRow).dy, lessThan(_viewHeight));
      expect(tester.getTopLeft(find.byType(TabBar)).dy, lessThan(tabBarTop));
    },
  );

  testWidgets('pull to refresh on the table fetches the standings once', (
    tester,
  ) async {
    final matches = await _pump(tester);
    final before = _standingsFetches(matches);

    await tester.dragFrom(_visiblePointOfTable(tester), const Offset(0, 400));
    await tester.pumpAndSettle();

    expect(_standingsFetches(matches), before + 1);
  });
}
