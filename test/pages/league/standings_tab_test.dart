import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/standings_table.dart';
import 'package:game_grid/controllers/standings_controller.dart';
import 'package:game_grid/design/tokens.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/league/standings_tab.dart';

import '../../fakes/fake_match_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

void main() {
  setUpAll(loadBundledRoboto);

  late FakeTeamService teams;
  late FakeMatchService matches;

  setUp(() {
    teams = FakeTeamService(
      teams: [
        Team(id: 'a', leagueId: 'league-1', name: 'Aces'),
        Team(id: 'b', leagueId: 'league-1', name: 'Blue Bears'),
        Team(id: 'c', leagueId: 'league-1', name: 'Cats'),
        Team(id: 'd', leagueId: 'league-1', name: 'Dogs'),
      ],
    );
    matches = FakeMatchService(
      matches: [_match('m1', 'a', 'b', 3, 0), _match('m2', 'c', 'd', 3, 1)],
    );
  });

  Future<StandingsController> pumpTab(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
  }) async {
    final controller = StandingsController(teams, matches, 'league-1');
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      Scaffold(body: StandingsTab(controller: controller)),
      deps: testAppDependencies(),
      locale: locale,
    );
    return controller;
  }

  testWidgets('shows a spinner while the first load is in flight', (
    tester,
  ) async {
    matches.gate = Completer<void>();
    final controller = await pumpTab(tester);

    final pending = controller.load();
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Aces'), findsNothing);

    matches.gate!.complete();
    await pending;
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('empty league shows the empty text and no table', (tester) async {
    teams.teams.clear();
    matches.matches.clear();
    final controller = await pumpTab(tester);

    await controller.load();
    await tester.pumpAndSettle();

    expect(find.text('No standings data available'), findsOneWidget);
    expect(find.text('Pts'), findsNothing);
  });

  testWidgets('error shows the message and Retry loads the table', (
    tester,
  ) async {
    teams.listError = const Network();
    final controller = await pumpTab(tester);

    await controller.load();
    await tester.pumpAndSettle();

    expect(
      find.text('Connection error. Check your internet connection.'),
      findsOneWidget,
    );
    expect(find.text('Aces'), findsNothing);

    teams.listError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Aces'), findsOneWidget);
    expect(
      find.text('Connection error. Check your internet connection.'),
      findsNothing,
    );
  });

  testWidgets(
    'data shows the table in rank order with the loaded announcement',
    (tester) async {
      final controller = await pumpTab(tester);

      await controller.load();
      await tester.pumpAndSettle();

      expect(find.text('Aces'), findsOneWidget);
      expect(find.text('Dogs'), findsOneWidget);
      expect(find.text('Pts'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Standings loaded. 4 teams displayed.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('skipped matches show the notice', (tester) async {
    matches.matches.add(_match('bad', 'a', 'c', 3, 3));
    final controller = await pumpTab(tester);

    await controller.load();
    await tester.pumpAndSettle();

    expect(controller.skippedMatches, 1);
    expect(
      find.text('One result was ignored because its score is not valid.'),
      findsOneWidget,
    );
    expect(find.text('Aces'), findsOneWidget);
  });

  testWidgets('the skipped notice starts AppSpacing.md below the tab top', (
    tester,
  ) async {
    matches.matches.add(_match('bad', 'a', 'c', 3, 3));
    final controller = await pumpTab(tester);

    await controller.load();
    await tester.pumpAndSettle();

    expect(
      tester
              .getTopLeft(
                find.text(
                  'One result was ignored because its score is not valid.',
                ),
              )
              .dy -
          tester.getTopLeft(find.byType(StandingsTab)).dy,
      AppSpacing.md,
    );
  });

  testWidgets(
    'the table without a notice starts AppSpacing.md below the tab top',
    (tester) async {
      final controller = await pumpTab(tester);

      await controller.load();
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.byType(StandingsTable)).dy -
            tester.getTopLeft(find.byType(StandingsTab)).dy,
        AppSpacing.md,
      );
    },
  );

  testWidgets('Polish skipped notice uses the plural forms', (tester) async {
    matches.matches.add(_match('bad', 'a', 'c', 3, 3));
    final controller = await pumpTab(tester, locale: const Locale('pl'));

    await controller.load();
    await tester.pumpAndSettle();
    expect(
      find.text('Pominięto 1 mecz z nieprawidłowym wynikiem.'),
      findsOneWidget,
    );

    matches.matches.add(_match('bad2', 'b', 'd', 0, 0));
    await controller.load();
    await tester.pumpAndSettle();
    expect(
      find.text('Pominięto 2 mecze z nieprawidłowym wynikiem.'),
      findsOneWidget,
    );
  });

  testWidgets('no skipped notice when every match is legal', (tester) async {
    final controller = await pumpTab(tester);

    await controller.load();
    await tester.pumpAndSettle();

    expect(find.textContaining('ignored because'), findsNothing);
  });

  testWidgets('Polish texts for the empty state and the headers', (
    tester,
  ) async {
    teams.teams.clear();
    matches.matches.clear();
    final controller = await pumpTab(tester, locale: const Locale('pl'));

    await controller.load();
    await tester.pumpAndSettle();
    expect(find.text('Brak danych tabeli'), findsOneWidget);

    teams.teams.add(Team(id: 'a', leagueId: 'league-1', name: 'Aces'));
    await controller.load();
    await tester.pumpAndSettle();
    expect(find.text('Drużyna'), findsOneWidget);
    expect(find.text('Pkt'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Tabela załadowana. Liczba drużyn: 1.'),
      findsOneWidget,
    );
  });
}

Match _match(
  String id,
  String home,
  String away,
  int homeScore,
  int awayScore,
) {
  final names = {'a': 'Aces', 'b': 'Blue Bears', 'c': 'Cats', 'd': 'Dogs'};
  return Match(
    id: id,
    scheduledAt: DateTime.utc(2026, 12, 6, 10),
    status: MatchStatus.finished,
    homeTeam: MatchTeam(id: home, name: names[home]!),
    awayTeam: MatchTeam(id: away, name: names[away]!),
    homeScore: homeScore,
    awayScore: awayScore,
  );
}
