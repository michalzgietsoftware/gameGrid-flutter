import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_list_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/pages/league/correct_result_dialog.dart';
import 'package:game_grid/pages/league/schedule_tab.dart';

import '../../fakes/fake_match_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// A FINISHED match with a 3:0 result in three sets (the owner correction opens it).
Match _finished() => Match(
  id: 'm-1',
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: MatchStatus.finished,
  homeScore: 3,
  awayScore: 0,
  setScores: const SetScores(
    sets: [
      SetScore(home: 25, away: 10),
      SetScore(home: 25, away: 12),
      SetScore(home: 25, away: 8),
    ],
  ),
  homeTeam: const MatchTeam(id: 'a', name: 'Alpha'),
  awayTeam: const MatchTeam(id: 'b', name: 'Bravo'),
);

Finder _reasonField() => find.byWidgetPredicate(
  (widget) =>
      widget is TextField &&
      widget.decoration?.labelText == 'Reason for the correction',
);

/// Mounts a button that opens the correction dialog for [match].
Future<FakeMatchService> _pump(
  WidgetTester tester, {
  FakeMatchService? service,
  Size size = const Size(800, 1600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final match = _finished();
  final matches = service ?? FakeMatchService(matches: [match]);
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: FilledButton(
            onPressed: () => showCorrectResultDialog(
              context,
              matches: matches,
              leagueId: 'league-1',
              match: match,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
    deps: testAppDependencies(matches: matches),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return matches;
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('the dialog shows the title, the sets and the reason field', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('Correct result'), findsOneWidget);
    expect(find.text('Alpha vs Bravo'), findsOneWidget);
    expect(_reasonField(), findsOneWidget);
    expect(find.text('Set 1'), findsOneWidget);
  });

  testWidgets('a blank reason is refused in the dialog with no service call', (
    tester,
  ) async {
    final service = await _pump(tester);

    await tester.enterText(_reasonField(), '   ');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Enter the reason for the correction.'), findsOneWidget);
    expect(service.recorder.countOf('correctResult'), 0);
    expect(find.text('Correct result'), findsOneWidget);
  });

  testWidgets(
    'a reason and a valid result save, close the dialog and show the snackbar',
    (tester) async {
      final service = await _pump(tester);

      await tester.enterText(_reasonField(), 'wrong set scores');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(service.recorder.countOf('correctResult'), 1);
      final call = service.recorder.calls.single;
      expect(call.method, 'correctResult');
      expect(call.args.last, 'wrong set scores');
      expect(find.text('Match result saved successfully!'), findsOneWidget);
      expect(find.text('Alpha vs Bravo'), findsNothing);
    },
  );

  testWidgets('a refused correction keeps the dialog open', (tester) async {
    final service = FakeMatchService(matches: [_finished()])
      ..correctResultResult = const Err(Forbidden());
    await _pump(tester, service: service);

    await tester.enterText(_reasonField(), 'wrong set scores');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(service.recorder.countOf('correctResult'), 1);
    expect(find.text('Correct result'), findsOneWidget);
  });

  testWidgets('a FINISHED row is tappable only with the correction right', (
    tester,
  ) async {
    final service = FakeMatchService(matches: [_finished()]);
    final controller = ScheduleListController(service, 'league-1');
    addTearDown(controller.dispose);
    await controller.load();

    await pumpApp(
      tester,
      Scaffold(
        body: ScheduleTab(
          controller: controller,
          canEnterResults: true,
          // Admin: results may be entered, a FINISHED result may not be corrected.
          canCorrectResults: false,
        ),
      ),
      deps: testAppDependencies(matches: service),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(RegExp('Edit result')), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Correct result'), findsNothing);
    expect(service.recorder.countOf('correctResult'), 0);
  });

  testWidgets('the owner sees the correction on a FINISHED row', (
    tester,
  ) async {
    final service = FakeMatchService(matches: [_finished()]);
    final controller = ScheduleListController(service, 'league-1');
    addTearDown(controller.dispose);
    await controller.load();

    await pumpApp(
      tester,
      Scaffold(
        body: ScheduleTab(
          controller: controller,
          canEnterResults: true,
          canCorrectResults: true,
        ),
      ),
      deps: testAppDependencies(matches: service),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(RegExp('Edit result')), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('Edit result')));
    await tester.pumpAndSettle();
    expect(find.text('Correct result'), findsOneWidget);
  });
}
