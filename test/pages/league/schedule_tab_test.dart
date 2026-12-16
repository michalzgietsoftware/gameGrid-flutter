import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_list_controller.dart';
import 'package:game_grid/design/tokens.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/pages/league/schedule_tab.dart';

import '../../fakes/fake_match_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// Local wall-clock time as a UTC instant, like the service returns it.
DateTime _at(int day, [int hour = 10, int minute = 30]) =>
    DateTime(2026, 12, day, hour, minute).toUtc();

/// Three matches on 6, 7 and 9 December. The 7th is finished with a set list.
List<Match> _fixtures() => [
  Match(
    id: 'm1',
    scheduledAt: _at(6),
    status: MatchStatus.scheduled,
    homeTeam: const MatchTeam(id: 'a', name: 'Alpha'),
    awayTeam: const MatchTeam(id: 'b', name: 'Bravo'),
  ),
  Match(
    id: 'm2',
    scheduledAt: _at(7, 18),
    status: MatchStatus.finished,
    homeTeam: const MatchTeam(id: 'c', name: 'Charlie'),
    awayTeam: const MatchTeam(id: 'd', name: 'Delta'),
    homeScore: 2,
    awayScore: 1,
    setScores: const SetScores(
      sets: [
        SetScore(home: 25, away: 20),
        SetScore(home: 18, away: 25),
        SetScore(home: 25, away: 18),
      ],
    ),
  ),
  Match(
    id: 'm3',
    scheduledAt: _at(9, 12),
    status: MatchStatus.scheduled,
    homeTeam: const MatchTeam(id: 'e', name: 'Echo'),
    awayTeam: const MatchTeam(id: 'f', name: 'Foxtrot'),
  ),
];

Future<FakeMatchService> _pump(
  WidgetTester tester, {
  List<Match>? matches,
  Locale locale = const Locale('en'),
  bool hold = false,
}) async {
  final service = FakeMatchService(matches: matches ?? _fixtures());
  final gate = hold ? Completer<void>() : null;
  service.gate = gate;
  final controller = ScheduleListController(service, 'league-1')..load();
  addTearDown(controller.dispose);
  await pumpApp(
    tester,
    Scaffold(body: ScheduleTab(controller: controller)),
    deps: testAppDependencies(),
    locale: locale,
  );
  if (!hold) await tester.pumpAndSettle();
  if (gate != null) {
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
  }
  return service;
}

/// Opens the date field with [label], picks [day] in the platform dialog and confirms it.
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

void _useNarrowView(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('shows the loading state until the matches arrive', (
    tester,
  ) async {
    await _pump(tester, hold: true);

    expect(find.text('Alpha'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('renders one row per match and the legend', (tester) async {
    await _pump(tester);

    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Charlie'), findsOneWidget);
    expect(find.text('Echo'), findsOneWidget);
    expect(find.text('2:1'), findsOneWidget);
    expect(find.text('25:20, 18:25, 25:18'), findsOneWidget);
    expect(find.text('vs'), findsNWidgets(2));
    // Legend and row pills share the same labels.
    expect(find.text('Planned'), findsNWidgets(3));
    expect(find.text('Finished'), findsNWidgets(2));
  });

  testWidgets(
    'the date fields default to the first match day and the day after the last',
    (tester) async {
      await _pump(tester);

      expect(find.text('Date from'), findsOneWidget);
      expect(find.text('Date to'), findsOneWidget);
      expect(find.text('Dec 6, 2026'), findsOneWidget);
      expect(find.text('Dec 10, 2026'), findsOneWidget);
    },
  );

  testWidgets('the first date field starts AppSpacing.md below the tab top', (
    tester,
  ) async {
    await _pump(tester);

    expect(
      tester.getTopLeft(find.byType(InputDecorator).first).dy -
          tester.getTopLeft(find.byType(ScheduleTab)).dy,
      AppSpacing.md,
    );
  });

  testWidgets('dates and labels follow the Polish locale', (tester) async {
    await _pump(tester, locale: const Locale('pl'));

    expect(find.text('Data od'), findsOneWidget);
    expect(find.text('Data do'), findsOneWidget);
    expect(find.text('6 gru 2026'), findsOneWidget);
    expect(find.text('Zaplanowany'), findsWidgets);
  });

  testWidgets('no matches: the empty state, and no filters', (tester) async {
    await _pump(tester, matches: []);

    expect(
      find.text(
        'Schedule will be available after generating the match calendar.',
      ),
      findsOneWidget,
    );
    expect(find.text('Date from'), findsNothing);
    expect(find.text('Date to'), findsNothing);
  });

  testWidgets('a failed load shows the error with a retry that reloads', (
    tester,
  ) async {
    final service = FakeMatchService(matches: _fixtures())
      ..listError = const Network();
    final controller = ScheduleListController(service, 'league-1')..load();
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      Scaffold(body: ScheduleTab(controller: controller)),
      deps: testAppDependencies(),
    );
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Alpha'), findsNothing);

    service.listError = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Alpha'), findsOneWidget);
    expect(service.recorder.countOf('listByLeague'), 2);
  });

  testWidgets('Date from keeps only the matches from the chosen day on', (
    tester,
  ) async {
    await _pump(tester);

    await _pickDay(tester, 'Date from', 7);

    expect(find.text('Alpha'), findsNothing);
    expect(find.text('Charlie'), findsOneWidget);
    expect(find.text('Echo'), findsOneWidget);
    expect(find.text('Dec 7, 2026'), findsOneWidget);
  });

  testWidgets('a range without matches shows the empty filter message', (
    tester,
  ) async {
    await _pump(tester);
    // No match on the 8th: from 8 keeps Echo (the 9th), to 8 leaves nothing.
    await _pickDay(tester, 'Date from', 8);
    expect(find.text('Echo'), findsOneWidget);

    await _pickDay(tester, 'Date to', 8);

    expect(find.text('Echo'), findsNothing);
    expect(
      find.text(
        'No matches in the selected date range. Change the filters to display the schedule.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the Date to picker cannot go before Date from', (tester) async {
    await _pump(tester);
    await _pickDay(tester, 'Date from', 7);

    await tester.tap(find.text('Dec 10, 2026'));
    await tester.pumpAndSettle();

    final dialog = tester.widget<DatePickerDialog>(
      find.byType(DatePickerDialog),
    );
    expect(dialog.firstDate, DateTime(2026, 12, 7));
    expect(dialog.lastDate, DateTime(2026, 12, 10));
  });

  for (final locale in [const Locale('en'), const Locale('pl')]) {
    testWidgets(
      '320 dp with long names and filters fits in ${locale.languageCode}',
      (tester) async {
        _useNarrowView(tester);
        const long = 'Gdańskie Wiewiórki Volleyball Club Academy Junior Team';
        await _pump(
          tester,
          locale: locale,
          matches: [
            Match(
              id: 'long',
              scheduledAt: _at(6),
              status: MatchStatus.finished,
              homeTeam: const MatchTeam(id: 'a', name: long),
              awayTeam: const MatchTeam(id: 'b', name: long),
              homeScore: 3,
              awayScore: 2,
              setScores: const SetScores(
                sets: [
                  SetScore(home: 25, away: 20),
                  SetScore(home: 18, away: 25),
                  SetScore(home: 25, away: 18),
                  SetScore(home: 20, away: 25),
                  SetScore(home: 15, away: 11),
                ],
              ),
            ),
            ..._fixtures().skip(1),
          ],
        );

        expect(tester.takeException(), isNull);
        expect(find.text(long), findsNWidgets(2));
      },
    );
  }

  group('results (S36)', () {
    /// Mounts the tab with [service] in the dependencies (the dialog saves through them).
    Future<List<int>> pumpResults(
      WidgetTester tester,
      FakeMatchService service, {
      required bool canEnterResults,
      bool withHook = true,
    }) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = ScheduleListController(service, 'league-1')..load();
      addTearDown(controller.dispose);
      final saves = <int>[];
      await pumpApp(
        tester,
        Scaffold(
          body: ScheduleTab(
            controller: controller,
            canEnterResults: canEnterResults,
            onResultSaved: withHook ? () => saves.add(1) : null,
          ),
        ),
        deps: testAppDependencies(matches: service),
      );
      await tester.pumpAndSettle();
      return saves;
    }

    testWidgets('a row tap opens the result dialog when results are allowed', (
      tester,
    ) async {
      final service = FakeMatchService(matches: _fixtures());
      await pumpResults(tester, service, canEnterResults: true);

      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();

      expect(find.text('Add match result'), findsOneWidget);
      expect(find.text('Alpha vs Bravo'), findsOneWidget);
    });

    testWidgets('a row tap does nothing when results are not allowed', (
      tester,
    ) async {
      final service = FakeMatchService(matches: _fixtures());
      await pumpResults(tester, service, canEnterResults: false);

      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();

      expect(find.text('Add match result'), findsNothing);
    });

    Future<void> saveThreeSets(WidgetTester tester) async {
      await tester.tap(find.text('Alpha'));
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

    testWidgets(
      'with onResultSaved the owner refreshes the list: the tab only calls the hook',
      (tester) async {
        final service = FakeMatchService(matches: _fixtures());
        final saves = await pumpResults(tester, service, canEnterResults: true);
        await saveThreeSets(tester);

        expect(find.text('Add match result'), findsNothing);
        expect(service.recorder.countOf('submitResult'), 1);
        // No fetch from the tab itself: the page refreshes the list once through the revision.
        expect(service.recorder.countOf('listByLeague'), 1);
        expect(saves, hasLength(1));
      },
    );

    testWidgets(
      'without onResultSaved a saved result refreshes the list silently and shows the new score',
      (tester) async {
        final service = FakeMatchService(matches: _fixtures());
        final saves = await pumpResults(
          tester,
          service,
          canEnterResults: true,
          withHook: false,
        );
        await saveThreeSets(tester);

        expect(find.text('Add match result'), findsNothing);
        expect(service.recorder.countOf('listByLeague'), 2);
        // The refresh keeps the list on screen: no loading state.
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('3:0'), findsOneWidget);
        expect(saves, isEmpty);
      },
    );

    testWidgets('pull to refresh reloads the list once', (tester) async {
      final service = FakeMatchService(matches: _fixtures());
      await pumpResults(tester, service, canEnterResults: false);
      final before = service.recorder.countOf('listByLeague');

      await tester.fling(find.text('Alpha'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();

      expect(service.recorder.countOf('listByLeague'), before + 1);
      expect(find.text('Alpha'), findsOneWidget);
    });
  });
}
