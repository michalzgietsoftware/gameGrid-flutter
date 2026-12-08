import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/error_view.dart';
import 'package:game_grid/components/standings_table.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/league/league_header.dart';
import 'package:game_grid/pages/league/match_row.dart';
import 'package:game_grid/pages/league/schedule_options_dialog.dart';
import 'package:game_grid/pages/league/schedule_tab.dart';
import 'package:game_grid/router/app_router.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_schedule_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/team_dialog_helpers.dart';
import '../../helpers/test_dependencies.dart';

League _league() => League(
  id: 'l1',
  userId: 'user-1',
  name: 'Summer Cup',
  seasonName: 'Season 2027',
  status: LeagueStatus.planned,
  startDate: DateTime.utc(2027, 3, 1, 12),
  isPublic: false,
  createdAt: DateTime.utc(2026, 1, 1, 12),
  updatedAt: DateTime.utc(2026, 1, 1, 12),
  version: 1,
);

List<Team> _fourTeams() => [
  for (final (i, name) in ['Alpha', 'Bravo', 'Charlie', 'Delta'].indexed)
    Team(id: 't$i', leagueId: 'l1', name: name),
];

/// One scheduled match between Alpha and Bravo, on 6 December 2026.
List<Match> _scheduled() => [
  Match(
    id: 'm1',
    scheduledAt: DateTime(2026, 12, 6, 18).toUtc(),
    status: MatchStatus.scheduled,
    homeTeam: const MatchTeam(id: 't0', name: 'Alpha'),
    awayTeam: const MatchTeam(id: 't1', name: 'Bravo'),
  ),
];

/// The fakes of one page test. The counters read the calls made to each one.
class _Fakes {
  _Fakes({List<Match>? matches})
    : leagues = FakeLeagueService(leagues: [_league()]),
      teams = FakeTeamService(teams: _fourTeams()),
      matches = FakeMatchService(matches: matches ?? _scheduled()),
      schedule = FakeScheduleService()..matchesCreated = 12;

  final FakeLeagueService leagues;
  final FakeTeamService teams;
  final FakeMatchService matches;
  final FakeScheduleService schedule;

  /// `listByLeague` calls without a status: the schedule list.
  int get scheduleFetches => _countListByLeague(null);

  /// `listByLeague` calls with FINISHED: the standings.
  int get standingsFetches => _countListByLeague(MatchStatus.finished);

  /// `getMine` calls: the league header.
  int get leagueFetches => leagues.recorder.countOf('getMine');

  int _countListByLeague(MatchStatus? status) => matches.recorder.calls
      .where((c) => c.method == 'listByLeague' && c.args[1] == status)
      .length;
}

/// Mounts the real route table at [location] with [fakes] (the league page and its tabs).
Future<GoRouter> _pump(
  WidgetTester tester, {
  required _Fakes fakes,
  required String location,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.5.0', envName: 'local'),
    leagues: fakes.leagues,
    teams: fakes.teams,
    matches: fakes.matches,
    schedule: fakes.schedule,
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
  router.go(location);
  await tester.pumpAndSettle();
  return router;
}

/// Saves a 3:0 result for the match of [team] through the Schedule tab's result dialog.
Future<void> _saveResult(WidgetTester tester, {String team = 'Alpha'}) async {
  await tester.tap(
    find.descendant(of: find.byType(ScheduleTab), matching: find.text(team)),
  );
  await tester.pumpAndSettle();
  for (var n = 1; n <= 3; n++) {
    await tester.enterText(find.byKey(ValueKey('set-$n-home')), '25');
    await tester.pump();
    await tester.enterText(find.byKey(ValueKey('set-$n-away')), '10');
    await tester.pump();
  }
  await tester.tap(find.widgetWithText(FilledButton, 'Save'));
  await tester.pumpAndSettle();
}

/// Two scheduled matches, on 6 and 7 December 2026.
List<Match> _twoDays() => [
  ..._scheduled(),
  Match(
    id: 'm2',
    scheduledAt: DateTime(2026, 12, 7, 18).toUtc(),
    status: MatchStatus.scheduled,
    homeTeam: const MatchTeam(id: 't2', name: 'Charlie'),
    awayTeam: const MatchTeam(id: 't3', name: 'Delta'),
  ),
];

/// A match on 20 December 2026: what a new schedule looks like after a generation.
List<Match> _newSchedule() => [
  Match(
    id: 'n1',
    scheduledAt: DateTime(2026, 12, 20, 18).toUtc(),
    status: MatchStatus.scheduled,
    homeTeam: const MatchTeam(id: 't0', name: 'Echo'),
    awayTeam: const MatchTeam(id: 't1', name: 'Foxtrot'),
  ),
];

/// Picks [day] in the date field labelled [label] through the platform date picker.
Future<void> _pickDay(WidgetTester tester, String label, int day) async {
  await tester.tap(
    find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
  );
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.text('$day'),
    ),
  );
  await tester.pump();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

/// Presses the Generate button of the Teams tab, then the Generate button of the options dialog.
Future<void> _generateFromDialog(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Generate schedule'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(ScheduleOptionsDialog),
      matching: find.widgetWithText(FilledButton, 'Generate schedule'),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledRoboto);

  group('a change bumps the revision once: each listener fetches once', () {
    testWidgets('a saved result refreshes the schedule, standings and header', (
      tester,
    ) async {
      final fakes = _Fakes();
      await _pump(tester, fakes: fakes, location: '/leagues/l1?tab=schedule');
      final schedule = fakes.scheduleFetches;
      final standings = fakes.standingsFetches;
      final league = fakes.leagueFetches;

      await _saveResult(tester);

      expect(fakes.matches.recorder.countOf('submitResult'), 1);
      expect(fakes.scheduleFetches, schedule + 1);
      expect(fakes.standingsFetches, standings + 1);
      expect(fakes.leagueFetches, league + 1);
      // The tab did not refresh itself on top of the page's refresh.
      expect(find.text('3:0'), findsOneWidget);
    });

    testWidgets('a generated schedule refreshes the three listeners', (
      tester,
    ) async {
      final fakes = _Fakes(matches: const []);
      await _pump(tester, fakes: fakes, location: '/leagues/l1?tab=teams');
      final schedule = fakes.scheduleFetches;
      final standings = fakes.standingsFetches;
      final league = fakes.leagueFetches;

      await _generateFromDialog(tester);

      expect(fakes.schedule.recorder.countOf('generate'), 1);
      expect(fakes.scheduleFetches, schedule + 1);
      expect(fakes.standingsFetches, standings + 1);
      expect(fakes.leagueFetches, league + 1);
      expect(find.byType(ScheduleTab), findsOneWidget);
    });

    testWidgets('an added team refreshes the three listeners', (tester) async {
      final fakes = _Fakes();
      await _pump(tester, fakes: fakes, location: '/leagues/l1?tab=teams');
      final schedule = fakes.scheduleFetches;
      final standings = fakes.standingsFetches;
      final league = fakes.leagueFetches;

      await tester.tap(find.widgetWithText(FilledButton, 'Add team'));
      await tester.pumpAndSettle();
      await enter(tester, name: 'Echo');
      await tapSave(tester);
      await tester.pumpAndSettle();

      expect(fakes.teams.recorder.countOf('add'), 1);
      expect(fakes.scheduleFetches, schedule + 1);
      expect(fakes.standingsFetches, standings + 1);
      expect(fakes.leagueFetches, league + 1);
    });

    testWidgets('a deleted team refreshes the three listeners', (tester) async {
      final fakes = _Fakes();
      await _pump(tester, fakes: fakes, location: '/leagues/l1?tab=teams');
      final schedule = fakes.scheduleFetches;
      final standings = fakes.standingsFetches;
      final league = fakes.leagueFetches;

      await tester.tap(find.widgetWithText(TextButton, 'Delete').first);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Delete'),
        ),
      );
      await tester.pumpAndSettle();

      expect(fakes.teams.recorder.countOf('delete'), 1);
      expect(fakes.scheduleFetches, schedule + 1);
      expect(fakes.standingsFetches, standings + 1);
      expect(fakes.leagueFetches, league + 1);
    });
  });

  group('pull to refresh', () {
    testWidgets('on the schedule: one silent fetch, the other tabs stay put', (
      tester,
    ) async {
      final fakes = _Fakes();
      await _pump(tester, fakes: fakes, location: '/leagues/l1?tab=schedule');
      final schedule = fakes.scheduleFetches;
      final standings = fakes.standingsFetches;
      final league = fakes.leagueFetches;

      await tester.fling(
        find.byType(MatchRow).first,
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(fakes.scheduleFetches, schedule + 1);
      expect(fakes.standingsFetches, standings);
      expect(fakes.leagueFetches, league);
    });

    testWidgets('on the standings: one silent fetch', (tester) async {
      final fakes = _Fakes(matches: const []);
      await _pump(tester, fakes: fakes, location: '/leagues/l1?tab=standings');
      expect(find.byType(StandingsTable), findsOneWidget);
      final schedule = fakes.scheduleFetches;
      final standings = fakes.standingsFetches;
      final league = fakes.leagueFetches;

      await tester.fling(
        find.byType(StandingsTable),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(fakes.standingsFetches, standings + 1);
      expect(fakes.scheduleFetches, schedule);
      expect(fakes.leagueFetches, league);
    });
  });

  group('the chosen date range and failures (S41)', () {
    testWidgets(
      'a generated schedule resets the chosen range to the new matches',
      (tester) async {
        final fakes = _Fakes(matches: _twoDays());
        await _pump(tester, fakes: fakes, location: '/leagues/l1?tab=schedule');
        await _pickDay(tester, 'Date from', 7);
        expect(find.text('Alpha'), findsNothing);
        expect(find.text('Charlie'), findsOneWidget);

        // The server replaces the matches; the generation runs from the Teams tab.
        fakes.matches.matches
          ..clear()
          ..addAll(_newSchedule());
        await tester.tap(find.widgetWithText(Tab, 'Teams'));
        await tester.pumpAndSettle();
        await _generateFromDialog(tester);

        expect(find.byType(ScheduleTab), findsOneWidget);
        expect(find.text('Echo'), findsOneWidget);
        expect(
          find.text(
            'No matches in the selected date range. Change the filters to display the schedule.',
          ),
          findsNothing,
        );
      },
    );

    testWidgets('a saved result keeps the chosen date range', (tester) async {
      final fakes = _Fakes(matches: _twoDays());
      await _pump(tester, fakes: fakes, location: '/leagues/l1?tab=schedule');
      await _pickDay(tester, 'Date from', 7);

      await _saveResult(tester, team: 'Charlie');

      expect(fakes.matches.recorder.countOf('submitResult'), 1);
      expect(find.text('Alpha'), findsNothing);
      expect(find.text('Charlie'), findsOneWidget);
      expect(find.text('3:0'), findsOneWidget);
    });

    testWidgets('a failing header reload after a saved result keeps the page', (
      tester,
    ) async {
      final fakes = _Fakes();
      await _pump(tester, fakes: fakes, location: '/leagues/l1?tab=schedule');
      fakes.leagues.getMineError = const Network();

      await _saveResult(tester);

      expect(fakes.matches.recorder.countOf('submitResult'), 1);
      expect(find.byType(TabBar), findsOneWidget);
      expect(find.byType(LeagueHeader), findsOneWidget);
      expect(find.byType(ErrorView), findsNothing);
      expect(find.text('3:0'), findsOneWidget);
    });

    testWidgets(
      'a failed first schedule load is loaded in full after a team is added',
      (tester) async {
        final fakes = _Fakes()..matches.listError = const Network();
        await _pump(tester, fakes: fakes, location: '/leagues/l1?tab=teams');
        fakes.matches.listError = null;

        await tester.tap(find.widgetWithText(FilledButton, 'Add team'));
        await tester.pumpAndSettle();
        await enter(tester, name: 'Echo');
        await tapSave(tester);
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(Tab, 'Schedule'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(ScheduleTab),
            matching: find.byType(ErrorView),
          ),
          findsNothing,
        );
        expect(find.text('Alpha'), findsOneWidget);
      },
    );
  });
}
