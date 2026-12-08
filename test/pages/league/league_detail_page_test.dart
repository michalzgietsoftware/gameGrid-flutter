import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/back_overlay_button.dart';
import 'package:game_grid/components/error_view.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/dashboard/dashboard_page.dart';
import 'package:game_grid/pages/league/league_header.dart';
import 'package:game_grid/pages/league/standings_tab.dart';
import 'package:game_grid/pages/league/schedule_tab.dart';
import 'package:game_grid/pages/league/teams_tab.dart';
import 'package:game_grid/router/app_router.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

const _lifecycleOn = FeatureFlags.allOn();
const _lifecycleOff = FeatureFlags(
  registerAccount: true,
  deleteLeague: true,
  lifecycle: false,
  detailPages: true,
);

League _league({
  String id = 'l1',
  String name = 'Summer Cup',
  LeagueStatus status = LeagueStatus.planned,
  DateTime? finishedAt,
  String userId = 'user-1',
}) {
  return League(
    id: id,
    userId: userId,
    name: name,
    seasonName: 'Season 2027',
    status: status,
    startDate: DateTime.utc(2027, 3, 1, 12),
    finishedAt: finishedAt,
    isPublic: false,
    createdAt: DateTime.utc(2026, 1, 1, 12),
    updatedAt: DateTime.utc(2026, 1, 1, 12),
    version: 1,
  );
}

/// Mounts the real route table (createRouter) at [location], with [leagues] and [flags].
Future<GoRouter> _pump(
  WidgetTester tester, {
  required String location,
  FakeLeagueService? leagues,
  FakeTeamService? teams,
  FakeMatchService? matches,
  FeatureFlags flags = _lifecycleOn,
  Locale locale = const Locale('en'),
}) async {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: flags,
    buildInfo: const BuildInfo(version: 'v0.3.0', envName: 'local'),
    leagues: leagues ?? FakeLeagueService(leagues: [_league()]),
    teams: teams,
    matches: matches,
  );
  final router = createRouter();
  await tester.pumpWidget(
    Dependencies(
      dependencies: deps,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  router.go(location);
  await tester.pumpAndSettle();
  return router;
}

/// The tab bar entry with [label] (the placeholder body shows the same text).
Finder _tab(String label) => find.widgetWithText(Tab, label);

/// The tab body widgets that are on stage (the TabBarView keeps the others off stage).
Finder get _onStageTab => find.byWidgetPredicate(
  (w) => w is TeamsTab || w is ScheduleTab || w is StandingsTab,
  skipOffstage: true,
);

void main() {
  setUpAll(loadBundledRoboto);

  group('header', () {
    testWidgets('lifecycle on: status badge, season, created, start date', (
      tester,
    ) async {
      await _pump(
        tester,
        location: '/leagues/l1',
        leagues: FakeLeagueService(leagues: [_league()]),
      );

      expect(find.text('Summer Cup'), findsWidgets);
      expect(find.text('Season 2027'), findsOneWidget);
      expect(find.text('Created: Jan 1, 2026'), findsOneWidget);
      expect(find.text('Start Date: Mar 1, 2027'), findsOneWidget);
      expect(find.text('PLANNED'), findsOneWidget);
      expect(find.textContaining('Finished:'), findsNothing);
    });

    testWidgets('lifecycle on: finished date only when finishedAt is set', (
      tester,
    ) async {
      await _pump(
        tester,
        location: '/leagues/l1',
        leagues: FakeLeagueService(
          leagues: [
            _league(
              status: LeagueStatus.finished,
              finishedAt: DateTime.utc(2027, 6, 30, 12),
            ),
          ],
        ),
      );

      expect(find.text('FINISHED'), findsOneWidget);
      expect(find.text('Finished: Jun 30, 2027'), findsOneWidget);
    });

    testWidgets('lifecycle off: no badge, no start or finished date', (
      tester,
    ) async {
      await _pump(
        tester,
        location: '/leagues/l1',
        flags: _lifecycleOff,
        leagues: FakeLeagueService(
          leagues: [
            _league(
              status: LeagueStatus.finished,
              finishedAt: DateTime.utc(2027, 6, 30, 12),
            ),
          ],
        ),
      );

      expect(find.text('Created: Jan 1, 2026'), findsOneWidget);
      expect(find.text('FINISHED'), findsNothing);
      expect(find.textContaining('Start Date:'), findsNothing);
      expect(find.textContaining('Finished:'), findsNothing);
    });

    testWidgets('Polish labels and dates', (tester) async {
      await _pump(tester, location: '/leagues/l1', locale: const Locale('pl'));

      expect(find.text('Utworzono: 1 sty 2026'), findsOneWidget);
      expect(find.text('Data startu: 1 mar 2027'), findsOneWidget);
      expect(find.text('PLANOWANA'), findsOneWidget);
    });
  });

  group('tabs', () {
    testWidgets('default tab is Teams and the tab labels are shown', (
      tester,
    ) async {
      await _pump(tester, location: '/leagues/l1');

      expect(_tab('Teams'), findsOneWidget);
      expect(_tab('Schedule'), findsOneWidget);
      expect(_tab('Standings'), findsOneWidget);
      expect(find.byType(TeamsTab), findsOneWidget);
    });

    testWidgets('tapping a tab shows it and writes ?tab= with replace', (
      tester,
    ) async {
      final router = await _pump(tester, location: '/leagues/l1');

      await tester.tap(_tab('Schedule'));
      await tester.pumpAndSettle();

      expect(currentLocation(router), '/leagues/l1?tab=schedule');
      expect(_onStageTab, findsOneWidget);
      expect(find.byType(ScheduleTab), findsOneWidget);

      await tester.tap(_tab('Standings'));
      await tester.pumpAndSettle();
      expect(currentLocation(router), '/leagues/l1?tab=standings');
      expect(find.byType(StandingsTab), findsOneWidget);

      // Replace, not push: the tab changes leave no extra entries in the stack.
      expect(router.canPop(), isFalse);
    });

    testWidgets('initial ?tab=standings selects Standings', (tester) async {
      await _pump(tester, location: '/leagues/l1?tab=standings');

      expect(find.byType(StandingsTab), findsOneWidget);
      expect(find.byType(TeamsTab), findsNothing);
    });

    testWidgets('a URL change moves the selected tab', (tester) async {
      final router = await _pump(tester, location: '/leagues/l1?tab=teams');

      router.go('/leagues/l1?tab=schedule');
      await tester.pumpAndSettle();

      expect(find.byType(ScheduleTab), findsOneWidget);
      expect(currentLocation(router), '/leagues/l1?tab=schedule');
    });

    testWidgets('unknown tab value falls back to Teams', (tester) async {
      await _pump(tester, location: '/leagues/l1?tab=bogus');

      expect(find.byType(TeamsTab), findsOneWidget);
    });
  });

  group('not found and errors', () {
    testWidgets('unknown id shows the not-found text, never a raw error', (
      tester,
    ) async {
      await _pump(
        tester,
        location: '/leagues/nope',
        leagues: FakeLeagueService(leagues: [_league()]),
      );

      expect(find.text('League not found.'), findsOneWidget);
      expect(find.text('Not found.'), findsNothing);
      expect(find.byType(TeamsTab), findsNothing);
    });

    testWidgets("another user's league shows the same not-found text", (
      tester,
    ) async {
      await _pump(
        tester,
        location: '/leagues/l1',
        leagues: FakeLeagueService(leagues: [_league(userId: 'user-2')]),
      );

      expect(find.text('League not found.'), findsOneWidget);
    });

    testWidgets('not found in Polish', (tester) async {
      await _pump(
        tester,
        location: '/leagues/nope',
        locale: const Locale('pl'),
      );

      expect(find.text('Nie znaleziono ligi.'), findsOneWidget);
      expect(find.text('League not found.'), findsNothing);
    });

    testWidgets('back to dashboard button goes to /dashboard', (tester) async {
      final router = await _pump(tester, location: '/leagues/nope');

      await tester.tap(find.text('Back to dashboard'));
      await tester.pumpAndSettle();

      expect(currentLocation(router), Routes.dashboard);
      expect(find.byType(DashboardPage), findsOneWidget);
    });

    testWidgets('other errors show the generic message and Retry', (
      tester,
    ) async {
      final fake = FakeLeagueService(leagues: [_league()])
        ..getMineError = const Network();
      await _pump(tester, location: '/leagues/l1', leagues: fake);

      expect(
        find.text('Connection error. Check your internet connection.'),
        findsOneWidget,
      );
      expect(find.text('League not found.'), findsNothing);

      fake.getMineError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Summer Cup'), findsWidgets);
      expect(find.byType(TeamsTab), findsOneWidget);
    });
  });

  group('swipe and id changes', () {
    testWidgets('a swipe writes ?tab= and pushes no route', (tester) async {
      final router = await _pump(tester, location: '/leagues/l1');

      await tester.fling(find.byType(TabBarView), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();

      expect(currentLocation(router), '/leagues/l1?tab=schedule');
      expect(find.byType(ScheduleTab), findsOneWidget);
      expect(router.canPop(), isFalse);
    });

    testWidgets('a league id change on the same route loads the new league', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        location: '/leagues/l1',
        leagues: FakeLeagueService(
          leagues: [
            _league(),
            _league(id: 'l2', name: 'Winter Cup'),
          ],
        ),
      );
      expect(find.text('Summer Cup'), findsWidgets);

      router.go('/leagues/l2');
      await tester.pumpAndSettle();

      expect(find.text('Winter Cup'), findsWidgets);
      expect(find.text('Summer Cup'), findsNothing);
    });

    testWidgets('a malformed id (service NotFound) shows the not-found text', (
      tester,
    ) async {
      await _pump(
        tester,
        location: '/leagues/abc',
        leagues: FakeLeagueService(leagues: [_league()])
          ..getMineError = const NotFound(),
      );

      expect(find.text('League not found.'), findsOneWidget);
      expect(find.text('Not found.'), findsNothing);
    });
  });

  group('back navigation', () {
    testWidgets('loaded page has a back button to the dashboard', (
      tester,
    ) async {
      final router = await _pump(tester, location: '/leagues/l1');

      expect(find.byTooltip('Back'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.arrow_back),
        ),
        findsNothing,
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(currentLocation(router), Routes.dashboard);
      expect(find.byType(DashboardPage), findsOneWidget);
    });

    testWidgets('not-found page keeps the back button', (tester) async {
      await _pump(
        tester,
        location: '/leagues/abc',
        leagues: FakeLeagueService(leagues: [_league()])
          ..getMineError = const NotFound(),
      );

      expect(find.byTooltip('Back'), findsOneWidget);
    });

    testWidgets('dashboard has no back button', (tester) async {
      await _pump(tester, location: Routes.dashboard);

      expect(find.byTooltip('Back'), findsNothing);
    });
  });

  group('back button clearance', () {
    // Narrow widths move the content below the button; 1400 dp keeps the side margin free.
    for (final width in [320.0, 600.0, 800.0, 1400.0]) {
      testWidgets('nothing intersects the back button at ${width.toInt()} dp', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await _pump(tester, location: '/leagues/l1');
        final button = tester.getRect(find.byType(BackOverlayButton));
        expect(
          button.overlaps(
            tester.getRect(
              find.descendant(
                of: find.byType(LeagueHeader),
                matching: find.text('Summer Cup'),
              ),
            ),
          ),
          isFalse,
          reason: 'league name',
        );
        expect(
          button.overlaps(tester.getRect(find.byType(TabBar))),
          isFalse,
          reason: 'tab bar',
        );

        await _pump(
          tester,
          location: '/leagues/abc',
          leagues: FakeLeagueService(leagues: [_league()])
            ..getMineError = const NotFound(),
        );
        expect(
          tester
              .getRect(find.byType(BackOverlayButton))
              .overlaps(tester.getRect(find.text('League not found.'))),
          isFalse,
          reason: 'not found',
        );

        await _pump(
          tester,
          location: '/leagues/l1',
          leagues: FakeLeagueService(leagues: [_league()])
            ..getMineError = const Network(),
        );
        expect(
          tester
              .getRect(find.byType(BackOverlayButton))
              .overlaps(tester.getRect(find.byType(ErrorView))),
          isFalse,
          reason: 'error',
        );
      });
    }
  });

  group('layout', () {
    for (final width in [320.0, 1000.0]) {
      testWidgets('no overflow at ${width.toInt()} dp in Polish', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await _pump(
          tester,
          location: '/leagues/l1',
          leagues: FakeLeagueService(
            leagues: [
              _league(
                name: 'Bardzo długa nazwa ligi siatkówki amatorskiej',
                status: LeagueStatus.finished,
                finishedAt: DateTime.utc(2027, 6, 30, 12),
              ),
            ],
          ),
          locale: const Locale('pl'),
        );

        expect(tester.takeException(), isNull);
      });
    }
  });

  group('standings fetch on tab entry (S40)', () {
    /// Standings read the FINISHED matches; the schedule reads every match.
    int standingsFetches(FakeMatchService matches) => matches.recorder.calls
        .where(
          (c) =>
              c.method == 'listByLeague' && c.args[1] == MatchStatus.finished,
        )
        .length;

    FakeTeamService teamsFake() => FakeTeamService(
      teams: [Team(id: 'a', leagueId: 'l1', name: 'Aces')],
    );

    testWidgets('Teams -> Standings fetches once more, without a spinner', (
      tester,
    ) async {
      final matches = FakeMatchService();
      await _pump(
        tester,
        location: '/leagues/l1?tab=teams',
        teams: teamsFake(),
        matches: matches,
      );
      // The page loads the standings on mount, whichever tab is shown.
      expect(standingsFetches(matches), 1);

      await tester.tap(_tab('Standings'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpAndSettle();
      expect(standingsFetches(matches), 2);
    });

    testWidgets('starting on ?tab=standings fetches once', (tester) async {
      final matches = FakeMatchService();
      await _pump(
        tester,
        location: '/leagues/l1?tab=standings',
        teams: teamsFake(),
        matches: matches,
      );

      expect(standingsFetches(matches), 1);
    });

    testWidgets(
      'Teams -> Standings -> Teams -> Standings adds one fetch per entry',
      (tester) async {
        final matches = FakeMatchService();
        await _pump(
          tester,
          location: '/leagues/l1?tab=teams',
          teams: teamsFake(),
          matches: matches,
        );

        await tester.tap(_tab('Standings'));
        await tester.pumpAndSettle();
        expect(standingsFetches(matches), 2);

        await tester.tap(_tab('Teams'));
        await tester.pumpAndSettle();
        expect(standingsFetches(matches), 2);

        await tester.tap(_tab('Standings'));
        await tester.pumpAndSettle();
        expect(standingsFetches(matches), 3);
      },
    );

    testWidgets('re-selecting the Standings tab does not fetch', (
      tester,
    ) async {
      final matches = FakeMatchService();
      await _pump(
        tester,
        location: '/leagues/l1?tab=standings',
        teams: teamsFake(),
        matches: matches,
      );

      await tester.tap(_tab('Standings'));
      await tester.pumpAndSettle();

      expect(standingsFetches(matches), 1);
    });
  });
}
