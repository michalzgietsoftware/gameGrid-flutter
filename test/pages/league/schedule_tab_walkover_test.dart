import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_list_controller.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/pages/league/schedule_tab.dart';

import '../../fakes/fake_match_service.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// Local wall-clock time as a UTC instant, like the service returns it.
DateTime _at(int day, [int hour = 10, int minute = 30]) =>
    DateTime(2026, 12, day, hour, minute).toUtc();

/// A finished match with a set list, not a walkover.
Match _finished() => Match(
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
);

void main() {
  group('walkover buttons (S160)', () {
    Match scheduled(String id, String home, String away, {DateTime? started}) =>
        Match(
          id: id,
          scheduledAt: _at(6),
          status: MatchStatus.scheduled,
          homeTeam: MatchTeam(id: '$id-h', name: home),
          awayTeam: MatchTeam(id: '$id-a', name: away),
          startedAt: started,
        );

    Match walkover() => Match(
      id: 'w1',
      scheduledAt: _at(7),
      status: MatchStatus.finished,
      homeTeam: const MatchTeam(id: 'wh', name: 'Whiskey'),
      awayTeam: const MatchTeam(id: 'wa', name: 'Yankee'),
      homeScore: 3,
      awayScore: 0,
      walkover: true,
    );

    /// Mounts the tab; [saves] counts the onResultSaved calls (the hook is set when [withHook]).
    Future<(FakeMatchService, List<int>)> pumpTab(
      WidgetTester tester,
      List<Match> matches, {
      bool canEnterResults = true,
      bool canCorrectResults = false,
      bool readOnly = false,
      bool withHook = false,
      Set<String> awaiting = const {},
    }) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final service = FakeMatchService(matches: matches)
        ..pendingIdsResult = Ok<Set<String>>(awaiting);
      final controller = ScheduleListController(service, 'league-1')..load();
      addTearDown(controller.dispose);
      final saves = <int>[];
      await pumpApp(
        tester,
        Scaffold(
          body: ScheduleTab(
            controller: controller,
            canEnterResults: canEnterResults,
            canCorrectResults: canCorrectResults,
            readOnly: readOnly,
            onResultSaved: withHook ? () => saves.add(1) : null,
          ),
        ),
        deps: testAppDependencies(matches: service),
      );
      await tester.pumpAndSettle();
      return (service, saves);
    }

    testWidgets(
      'shows for a scheduled, not started match without a pending result',
      (tester) async {
        await pumpTab(tester, [scheduled('a', 'Alpha', 'Bravo')]);

        expect(find.byTooltip('Walkover'), findsOneWidget);
      },
    );

    testWidgets('hidden for a started match', (tester) async {
      await pumpTab(tester, [
        scheduled('a', 'Alpha', 'Bravo', started: DateTime.utc(2026, 12, 6, 9)),
      ]);

      expect(find.byTooltip('Walkover'), findsNothing);
    });

    testWidgets('hidden while a referee result awaits approval', (
      tester,
    ) async {
      await pumpTab(
        tester,
        [scheduled('a', 'Alpha', 'Bravo'), scheduled('b', 'Echo', 'Foxtrot')],
        awaiting: {'a'},
      );

      expect(find.byTooltip('Walkover'), findsOneWidget);
    });

    testWidgets('hidden for a match that is not SCHEDULED', (tester) async {
      await pumpTab(tester, [_finished()]);

      expect(find.text('Charlie'), findsOneWidget);
      expect(find.byTooltip('Walkover'), findsNothing);
    });

    testWidgets('hidden when results cannot be entered', (tester) async {
      await pumpTab(tester, [
        scheduled('a', 'Alpha', 'Bravo'),
      ], canEnterResults: false);

      expect(find.byTooltip('Walkover'), findsNothing);
    });

    testWidgets('hidden in the read-only view', (tester) async {
      await pumpTab(tester, [scheduled('a', 'Alpha', 'Bravo')], readOnly: true);

      expect(find.byTooltip('Walkover'), findsNothing);
    });

    Future<void> recordWalkoverFor(WidgetTester tester, String team) async {
      await tester.tap(find.byTooltip('Walkover'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(team),
        ),
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Walkover'));
      await tester.pumpAndSettle();
    }

    testWidgets('a saved walkover reloads the list without the hook', (
      tester,
    ) async {
      final (service, _) = await pumpTab(tester, [
        scheduled('a', 'Alpha', 'Bravo'),
      ]);
      final before = service.recorder.countOf('listByLeague');

      await recordWalkoverFor(tester, 'Alpha');

      expect(service.recorder.countOf('recordWalkover'), 1);
      expect(service.recorder.countOf('listByLeague'), before + 1);
      expect(find.text('w.o.'), findsOneWidget);
    });

    testWidgets('a saved walkover calls onResultSaved and does not reload', (
      tester,
    ) async {
      final (service, saves) = await pumpTab(tester, [
        scheduled('a', 'Alpha', 'Bravo'),
      ], withHook: true);
      final before = service.recorder.countOf('listByLeague');

      await recordWalkoverFor(tester, 'Bravo');

      expect(saves, [1]);
      expect(service.recorder.countOf('listByLeague'), before);
    });

    testWidgets('Clear walkover: shown to the owner for a walkover only', (
      tester,
    ) async {
      await pumpTab(tester, [walkover(), _finished()], canCorrectResults: true);

      expect(find.byTooltip('Clear walkover'), findsOneWidget);
    });

    testWidgets('Clear walkover: hidden for an admin (no canCorrectResults)', (
      tester,
    ) async {
      await pumpTab(tester, [walkover()]);
      expect(find.byTooltip('Clear walkover'), findsNothing);
    });

    testWidgets('Clear walkover: hidden in the read-only view', (tester) async {
      await pumpTab(
        tester,
        [walkover()],
        canCorrectResults: true,
        readOnly: true,
      );
      expect(find.byTooltip('Clear walkover'), findsNothing);
    });

    testWidgets('Clear walkover: a reason, then the list reloads', (
      tester,
    ) async {
      final (service, _) = await pumpTab(tester, [
        walkover(),
      ], canCorrectResults: true);
      final before = service.recorder.countOf('listByLeague');

      await tester.tap(find.byTooltip('Clear walkover'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'the team did show up');
      await tester.tap(find.widgetWithText(FilledButton, 'Clear walkover'));
      await tester.pumpAndSettle();

      final call = service.recorder.calls.firstWhere(
        (c) => c.method == 'clearWalkover',
      );
      expect(call.args, ['w1', 'the team did show up']);
      expect(service.recorder.countOf('listByLeague'), before + 1);
      expect(find.text('Walkover cleared.'), findsOneWidget);
    });
  });
}
