import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/league/league_detail_page.dart';
import 'package:game_grid/pages/league/league_header.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

/// S87 on the league header: the visibility badge always, the owner switch only when a callback is
/// given, and the switch is disabled while a change is in flight.

final _deps = fakeDependencies(
  preferences: FakePreferencesService(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.6.0', envName: 'local'),
);

League _league({required bool isPublic}) {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: 'league-1',
    userId: 'user-1',
    name: 'Monday Cup',
    seasonName: 'Season 2027',
    status: LeagueStatus.planned,
    startDate: DateTime.utc(2027, 3, 1, 18),
    isPublic: isPublic,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'shows the badge and no switch without a callback (public page)',
    (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: LeagueHeader(
            league: _league(isPublic: true),
            showLifecycle: false,
          ),
        ),
        deps: _deps,
      );

      expect(find.text('Public'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
    },
  );

  testWidgets('the owner switch calls back with the new value', (tester) async {
    bool? requested;
    await pumpApp(
      tester,
      Scaffold(
        body: LeagueHeader(
          league: _league(isPublic: false),
          showLifecycle: false,
          onVisibilityChanged: (value) => requested = value,
        ),
      ),
      deps: _deps,
    );

    expect(find.text('Private'), findsOneWidget);
    expect(find.text('Public league (visible to everyone)'), findsOneWidget);
    expect(
      find.text(
        'Anyone with the link can see standings, schedule and matches.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();

    expect(requested, isTrue);
  });

  testWidgets('the switch is disabled while a change is in flight', (
    tester,
  ) async {
    await pumpApp(
      tester,
      Scaffold(
        body: LeagueHeader(
          league: _league(isPublic: false),
          showLifecycle: false,
          onVisibilityChanged: (_) {},
          visibilityBusy: true,
        ),
      ),
      deps: _deps,
    );

    final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(tile.onChanged, isNull);
  });

  testWidgets('owner header has no overflow at 320 dp, text scale 2', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(
      tester,
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 800),
          textScaler: TextScaler.linear(2),
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: LeagueHeader(
              league: _league(isPublic: false),
              showLifecycle: true,
              onVisibilityChanged: (_) {},
            ),
          ),
        ),
      ),
      deps: _deps,
      locale: const Locale('pl'),
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(SwitchListTile), findsOneWidget);
  });

  testWidgets(
    'compact header (S166): name and badge on one line, meta lines short',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(
        tester,
        Scaffold(
          body: LeagueHeader(
            league: _league(isPublic: true),
            showLifecycle: true,
          ),
        ),
        deps: _deps,
      );

      final name = tester.getRect(find.text('Monday Cup'));
      final status = tester.getRect(find.text('PLANNED'));
      expect((name.center.dy - status.center.dy).abs(), lessThan(12));
      final season = tester.getRect(find.text('Season 2027'));
      final badge = tester.getRect(find.text('Public'));
      expect((season.center.dy - badge.center.dy).abs(), lessThan(8));
      // On a wide screen season, visibility and the dates share one line.
      final start = tester.getRect(find.text('Start Date: Mar 1, 2027'));
      final created = tester.getRect(find.text('Created: Jan 1, 2026'));
      expect((season.center.dy - start.center.dy).abs(), lessThan(8));
      expect((season.center.dy - created.center.dy).abs(), lessThan(8));
    },
  );

  testWidgets(
    'tab bar starts within 220 dp of the content top with the readiness notice at 1100 dp',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final created = DateTime.utc(2020, 1, 1);
      final league = League(
        id: 'l1',
        userId: 'user-1',
        name: 'Monday Cup',
        seasonName: 'Season 2027',
        status: LeagueStatus.planned,
        // The start date has passed and there are no teams: the readiness notice shows.
        startDate: DateTime.utc(2020, 3, 1, 18),
        isPublic: true,
        createdAt: created,
        updatedAt: created,
        version: 1,
      );
      await pumpTestRouter(
        tester,
        deps: testAppDependencies(
          leagues: FakeLeagueService(leagues: [league]),
          siteUrl: 'https://gamegrid.example/',
        ),
        location: Routes.leaguePath('l1'),
        routes: [
          GoRoute(
            path: Routes.league,
            builder: (context, state) => LeagueDetailPage(
              leagueId: state.pathParameters['leagueId']!,
              tab: LeagueTab.fromQuery(
                state.uri.queryParameters[Routes.leagueTabQuery],
              ),
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Start date reached'), findsWidgets);
      // One readiness box: the header notice, not the min-teams box of the Teams tab.
      expect(
        find.textContaining('At least 4 teams are required'),
        findsNothing,
      );
      final top = tester.getTopLeft(find.byType(LeagueHeader)).dy;
      final tabs = tester.getTopLeft(find.byType(TabBar)).dy;
      expect(tabs - top, lessThan(220));
    },
  );

  group('readiness box on the league page (S166)', () {
    Future<void> pumpPlanned(
      WidgetTester tester, {
      required DateTime startDate,
      required FeatureFlags flags,
    }) async {
      final created = DateTime.utc(2020, 1, 1);
      final league = League(
        id: 'l1',
        userId: 'user-1',
        name: 'Monday Cup',
        seasonName: 'Season 2027',
        status: LeagueStatus.planned,
        startDate: startDate,
        isPublic: false,
        createdAt: created,
        updatedAt: created,
        version: 1,
      );
      await pumpTestRouter(
        tester,
        deps: fakeDependencies(
          preferences: FakePreferencesService(),
          flags: flags,
          buildInfo: const BuildInfo(version: 'v0.6.0', envName: 'local'),
          leagues: FakeLeagueService(leagues: [league]),
          teams: FakeTeamService(
            teams: const [Team(id: 't1', leagueId: 'l1', name: 'Team 1')],
          ),
        ),
        location: Routes.leaguePath('l1'),
        routes: [
          GoRoute(
            path: Routes.league,
            builder: (context, state) => LeagueDetailPage(
              leagueId: state.pathParameters['leagueId']!,
              tab: LeagueTab.fromQuery(
                state.uri.queryParameters[Routes.leagueTabQuery],
              ),
            ),
          ),
        ],
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'before the start date the min-teams box shows and the header has no notice',
      (tester) async {
        await pumpPlanned(
          tester,
          startDate: DateTime.utc(2030, 3, 1, 18),
          flags: const FeatureFlags.allOn(),
        );

        expect(
          find.textContaining('At least 4 teams are required'),
          findsOneWidget,
        );
        expect(find.textContaining('Start date reached'), findsNothing);
      },
    );

    testWidgets(
      'with lifecycle off the min-teams box shows even after the start date',
      (tester) async {
        await pumpPlanned(
          tester,
          startDate: DateTime.utc(2020, 3, 1, 18),
          flags: const FeatureFlags(
            registerAccount: true,
            deleteLeague: true,
            lifecycle: false,
            detailPages: true,
          ),
        );

        expect(find.textContaining('Start date reached'), findsNothing);
        expect(
          find.textContaining('At least 4 teams are required'),
          findsOneWidget,
        );
      },
    );
  });
}
