import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/league/schedule_tab.dart';
import 'package:game_grid/pages/league/schedule_generate_section.dart';
import 'package:game_grid/pages/league/schedule_options_dialog.dart';
import 'package:game_grid/router/app_router.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_schedule_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/test_dependencies.dart';

League _league({String id = 'l1', String name = 'Summer Cup'}) => League(
  id: id,
  userId: 'user-1',
  name: name,
  seasonName: 'Season 2027',
  status: LeagueStatus.planned,
  startDate: DateTime.utc(2027, 3, 1, 12),
  isPublic: false,
  createdAt: DateTime.utc(2026, 1, 1, 12),
  updatedAt: DateTime.utc(2026, 1, 1, 12),
  version: 1,
);

List<Team> _fourTeams() => [
  for (var i = 1; i <= 4; i++) Team(id: 't$i', leagueId: 'l1', name: 'Team $i'),
];

/// Mounts the real route table on the league page's Teams tab and returns the router.
Future<GoRouter> _pump(
  WidgetTester tester, {
  required FakeLeagueService leagues,
  required FakeScheduleService schedule,
  FakeMatchService? matches,
}) async {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.4.0', envName: 'local'),
    leagues: leagues,
    teams: FakeTeamService(teams: _fourTeams()),
    schedule: schedule,
    matches: matches,
  );
  final router = createRouter();
  await tester.pumpWidget(
    Dependencies(
      dependencies: deps,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        locale: const Locale('en'),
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
  router.go('/leagues/l1?tab=teams');
  await tester.pumpAndSettle();
  return router;
}

/// Presses the Teams tab Generate button, then the Generate button of the options dialog.
Future<void> _generateFromDialog(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(OutlinedButton, 'Generate schedule'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(ScheduleOptionsDialog),
      matching: find.widgetWithText(FilledButton, 'Generate schedule'),
    ),
  );
}

/// The index of the tab bar on the league page (0 Teams, 1 Schedule, 2 Standings).
int _selectedTab(WidgetTester tester) =>
    tester.widget<TabBar>(find.byType(TabBar)).controller!.index;

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'success: snackbar, Schedule tab selected and the league reloaded',
    (tester) async {
      final leagues = FakeLeagueService(leagues: [_league()]);
      final schedule = FakeScheduleService()..matchesCreated = 12;
      final matches = FakeMatchService();
      final router = await _pump(
        tester,
        leagues: leagues,
        schedule: schedule,
        matches: matches,
      );
      final loadsBefore = leagues.recorder.countOf('getMine');
      final matchLoadsBefore = matches.recorder.countOf('listByLeague');
      expect(_selectedTab(tester), 0);

      await _generateFromDialog(tester);
      await tester.pumpAndSettle();

      expect(find.text('Schedule generated! (12 matches)'), findsWidgets);
      expect(schedule.recorder.countOf('generate'), 1);
      expect(
        router.routeInformationProvider.value.uri.toString(),
        '/leagues/l1?tab=schedule',
      );
      expect(_selectedTab(tester), 1);
      expect(find.byType(ScheduleTab), findsOneWidget);
      expect(leagues.recorder.countOf('getMine'), loadsBefore + 1);
      // The schedule list and the standings each refresh once (S41 revision).
      expect(matches.recorder.countOf('listByLeague'), matchLoadsBefore + 2);
    },
  );

  testWidgets(
    'league changed while generating: no navigation, banner or snackbar for the new league',
    (tester) async {
      final gate = Completer<void>();
      final leagues = FakeLeagueService(
        leagues: [
          _league(),
          _league(id: 'l2', name: 'Winter Cup'),
        ],
      );
      final schedule = FakeScheduleService()
        ..matchesCreated = 12
        ..gate = gate;
      final router = await _pump(tester, leagues: leagues, schedule: schedule);

      await _generateFromDialog(tester);
      await tester.pump();
      expect(schedule.recorder.countOf('generate'), 1);

      // The user opens another league on the same route while the request is in flight.
      router.go('/leagues/l2?tab=teams');
      await tester.pumpAndSettle();
      expect(find.text('Winter Cup'), findsWidgets);

      gate.complete();
      await tester.pumpAndSettle();

      expect(
        router.routeInformationProvider.value.uri.toString(),
        '/leagues/l2?tab=teams',
      );
      expect(_selectedTab(tester), 0);
      expect(find.byKey(scheduleSuccessKey), findsNothing);
      expect(find.text('Schedule generated! (12 matches)'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    },
  );
}
