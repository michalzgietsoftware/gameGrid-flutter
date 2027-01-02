import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/standings_table.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/not_found_page.dart';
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

const _leagueId = 'l1';
const _owner = AppUser(id: 'owner', email: 'owner@example.com');
const _other = AppUser(id: 'other', email: 'other@example.com');

const _names = ['Red Hawks', 'Blue Foxes', 'Green Bears'];

League _league({bool isPublic = true}) => League(
  id: _leagueId,
  userId: _owner.id,
  name: 'Summer Cup',
  seasonName: 'Season 2027',
  status: LeagueStatus.started,
  startDate: DateTime.utc(2027, 3, 1, 12),
  isPublic: isPublic,
  createdAt: DateTime.utc(2026, 1, 1, 12),
  updatedAt: DateTime.utc(2026, 1, 1, 12),
  version: 1,
);

List<Team> _teams() => [
  for (var i = 0; i < _names.length; i++)
    Team(id: 't$i', leagueId: _leagueId, name: _names[i]),
];

/// A finished 3:0 (home wins) and a scheduled match, so the table and the schedule both have rows.
List<Match> _matches() => [
  Match(
    id: 'm1',
    scheduledAt: DateTime.utc(2027, 3, 6, 17),
    status: MatchStatus.finished,
    homeTeam: const MatchTeam(id: 't0', name: 'Red Hawks'),
    awayTeam: const MatchTeam(id: 't1', name: 'Blue Foxes'),
    homeScore: 3,
    awayScore: 0,
  ),
  Match(
    id: 'm2',
    scheduledAt: DateTime.utc(2027, 3, 13, 17),
    status: MatchStatus.scheduled,
    homeTeam: const MatchTeam(id: 't1', name: 'Blue Foxes'),
    awayTeam: const MatchTeam(id: 't2', name: 'Green Bears'),
  ),
];

/// Mounts the public page for [signedIn] (null = visitor). [isPublic] false makes the league private.
Future<GoRouter> _pump(
  WidgetTester tester, {
  AppUser? signedIn,
  bool isPublic = true,
  Locale locale = const Locale('en'),
  String? location,
}) async {
  final deps = testAppDependencies(
    leagues: FakeLeagueService(leagues: [_league(isPublic: isPublic)]),
    teams: FakeTeamService(teams: _teams()),
    matches: FakeMatchService(matches: _matches()),
  );
  (deps.auth as FakeAuthService).currentUser = signedIn;
  deps.session.start();
  final router = await pumpTestRouter(
    tester,
    deps: deps,
    location: location ?? Routes.publicLeaguePath(_leagueId),
    locale: locale,
    routes: [
      GoRoute(
        path: Routes.publicLeague,
        builder: (context, state) => PublicLeaguePage(
          leagueId: state.pathParameters['leagueId']!,
          tab: PublicLeagueTab.fromQuery(
            state.uri.queryParameters[Routes.leagueTabQuery],
          ),
        ),
      ),
      labelledRoute(Routes.league, 'ADMIN LEAGUE'),
      labelledRoute(Routes.match, 'MATCH PAGE'),
    ],
  );
  await tester.pumpAndSettle();
  return router;
}

/// A phone-width view at [textScale]; the page must lay out without errors.
void _narrow(WidgetTester tester, {double textScale = 1}) {
  tester.view.physicalSize = const Size(320, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Mutating controls of the admin league page. None may appear on the public page.
void _expectNoMutationControls(WidgetTester tester) {
  for (final label in [
    'Add result',
    'Edit result',
    'Generate schedule',
    'Add team',
    'Edit',
    'Delete',
    'Archive',
  ]) {
    expect(find.bySemanticsLabel(label), findsNothing, reason: label);
    expect(find.text(label), findsNothing, reason: label);
  }
  expect(find.byIcon(Icons.add), findsNothing);
  expect(find.byIcon(Icons.edit_outlined), findsNothing);
  expect(find.byIcon(Icons.edit), findsNothing);
  expect(find.byIcon(Icons.delete_outline), findsNothing);
}

void main() {
  setUpAll(loadBundledRoboto);

  group('PublicLeaguePage ?tab= (S168)', () {
    testWidgets('switching tabs writes ?tab= to the address', (tester) async {
      final router = await _pump(tester);
      String location() => router.routeInformationProvider.value.uri.toString();

      await tester.tap(find.widgetWithText(Tab, 'Schedule'));
      await tester.pumpAndSettle();
      expect(location(), '/public/leagues/l1?tab=schedule');

      await tester.tap(find.widgetWithText(Tab, 'Standings'));
      await tester.pumpAndSettle();
      expect(location(), '/public/leagues/l1?tab=standings');
    });

    testWidgets('opening ?tab=schedule opens the schedule tab', (tester) async {
      await _pump(tester, location: '/public/leagues/l1?tab=schedule');

      expect(find.byType(StandingsTable), findsNothing);
      expect(find.text('Green Bears'), findsWidgets);
    });

    testWidgets('an unknown ?tab= opens standings', (tester) async {
      await _pump(tester, location: '/public/leagues/l1?tab=nope');

      expect(find.byType(StandingsTable), findsOneWidget);
    });
  });

  group('PublicLeaguePage for a visitor', () {
    testWidgets('shows the league, the read-only label and the standings', (
      tester,
    ) async {
      await _pump(tester);

      expect(find.text('Summer Cup'), findsWidgets);
      expect(find.text('Season 2027'), findsOneWidget);
      expect(find.text('Read-only view'), findsOneWidget);
      expect(find.text('Standings'), findsOneWidget);
      expect(find.text('Schedule'), findsOneWidget);
      expect(find.byType(StandingsTable), findsOneWidget);
      // Points order: the 3:0 winner first.
      expect(find.text('Red Hawks'), findsWidgets);
      expect(find.text('Open in admin'), findsNothing);
    });

    testWidgets('has no mutation controls on the standings tab', (
      tester,
    ) async {
      await _pump(tester);

      _expectNoMutationControls(tester);
    });

    testWidgets('has no mutation controls on the schedule tab either', (
      tester,
    ) async {
      await _pump(tester);
      await tester.tap(find.text('Schedule'));
      await tester.pumpAndSettle();

      expect(find.text('Blue Foxes'), findsWidgets);
      _expectNoMutationControls(tester);
    });

    testWidgets('a match row arrow opens the match page', (tester) async {
      await _pump(tester);
      await tester.tap(find.text('Schedule'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_forward).first);
      await tester.pumpAndSettle();

      expect(find.text('MATCH PAGE'), findsOneWidget);
    });

    testWidgets('a private league is NotFound (the 404 page)', (tester) async {
      await _pump(tester, isPublic: false);

      expect(find.byType(NotFoundPage), findsOneWidget);
      expect(find.text('Summer Cup'), findsNothing);
    });

    testWidgets('a visitor does not see the owner link', (tester) async {
      await _pump(tester, signedIn: _other);

      expect(find.text('Open in admin'), findsNothing);
      expect(find.text('Read-only view'), findsOneWidget);
    });
  });

  group('PublicLeaguePage for the owner', () {
    testWidgets('shows the same read-only page with the admin link', (
      tester,
    ) async {
      await _pump(tester, signedIn: _owner);

      expect(find.text('Read-only view'), findsOneWidget);
      expect(find.text('Open in admin'), findsOneWidget);
      _expectNoMutationControls(tester);
    });

    testWidgets('the admin link opens the league page', (tester) async {
      await _pump(tester, signedIn: _owner);

      await tester.tap(find.text('Open in admin'));
      await tester.pumpAndSettle();

      expect(find.text('ADMIN LEAGUE'), findsOneWidget);
    });
  });

  group('PublicLeaguePage layout', () {
    for (final locale in [const Locale('en'), const Locale('pl')]) {
      testWidgets(
        '320 dp with text scale 2 has no overflow (${locale.languageCode})',
        (tester) async {
          _narrow(tester, textScale: 2);

          await _pump(tester, signedIn: _owner, locale: locale);
          await tester.tap(
            find.text(locale.languageCode == 'pl' ? 'Terminarz' : 'Schedule'),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(
            find.text(
              locale.languageCode == 'pl' ? 'Otwórz w panelu' : 'Open in admin',
            ),
            findsOneWidget,
          );
        },
      );
    }

    testWidgets('Polish labels', (tester) async {
      await _pump(tester, signedIn: _owner, locale: const Locale('pl'));

      expect(find.text('Widok tylko do odczytu'), findsOneWidget);
      expect(find.text('Otwórz w panelu'), findsOneWidget);
      expect(find.text('Tabela'), findsOneWidget);
      expect(find.text('Terminarz'), findsOneWidget);
    });
  });
}
