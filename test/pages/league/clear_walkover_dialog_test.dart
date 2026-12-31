import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_list_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/pages/league/clear_walkover_dialog.dart';
import 'package:game_grid/pages/league/match_row.dart';

import '../../fakes/fake_match_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

Match _walkover() => Match(
  id: 'm-1',
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: MatchStatus.finished,
  homeTeam: const MatchTeam(id: 't-1', name: 'Red Hawks'),
  awayTeam: const MatchTeam(id: 't-2', name: 'Blue Foxes'),
  homeScore: 3,
  awayScore: 0,
  walkover: true,
);

/// Opens the clear walkover dialog; [opened] receives its result.
Future<FakeMatchService> _open(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  Result<Match>? answer,
  void Function(bool)? opened,
}) async {
  final service = FakeMatchService(matches: [_walkover()])
    ..clearWalkoverResult = answer;
  final schedule = ScheduleListController(service, 'league-1');
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            final cleared = await showClearWalkoverDialog(
              context,
              schedule: schedule,
              match: _walkover(),
            );
            opened?.call(cleared);
          },
          child: const Text('open'),
        ),
      ),
    ),
    deps: testAppDependencies(),
    locale: locale,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return service;
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('shows the title, the explanation and the reason field (EN)', (
    tester,
  ) async {
    await _open(tester);

    expect(find.text('Clear the walkover'), findsOneWidget);
    expect(find.textContaining('goes back to scheduled'), findsOneWidget);
    expect(find.text('Reason for the correction'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Clear walkover'), findsOneWidget);
  });

  testWidgets('Polish texts', (tester) async {
    await _open(tester, locale: const Locale('pl'));

    expect(find.text('Cofnij walkower'), findsNWidgets(2));
    expect(find.textContaining('Mecz wraca do rozegrania'), findsOneWidget);
    expect(find.text('Powód korekty'), findsOneWidget);
  });

  testWidgets('a blank reason is refused with no call', (tester) async {
    final service = await _open(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Clear walkover'));
    await tester.pump();

    expect(find.text('Enter the reason for the correction.'), findsOneWidget);
    expect(service.recorder.calls, isEmpty);
  });

  testWidgets('confirm sends the trimmed reason, closes with true, snackbar', (
    tester,
  ) async {
    bool? cleared;
    final service = await _open(tester, opened: (v) => cleared = v);

    await tester.enterText(find.byType(TextField), '  wrong team  ');
    await tester.tap(find.widgetWithText(FilledButton, 'Clear walkover'));
    await tester.pumpAndSettle();

    expect(service.recorder.calls.single.method, 'clearWalkover');
    expect(service.recorder.calls.single.args, ['m-1', 'wrong team']);
    expect(cleared, isTrue);
    expect(find.text('Clear the walkover'), findsNothing);
    expect(find.text('Walkover cleared.'), findsOneWidget);
  });

  testWidgets('Cancel closes with false and calls nothing', (tester) async {
    bool? cleared;
    final service = await _open(tester, opened: (v) => cleared = v);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(cleared, isFalse);
    expect(service.recorder.calls, isEmpty);
  });

  testWidgets('a referee on the next match keeps the dialog open (EN)', (
    tester,
  ) async {
    bool? cleared;
    await _open(
      tester,
      answer: const Err(Conflict(ConflictKind.walkoverNextMatchAssigned)),
      opened: (v) => cleared = v,
    );

    await tester.enterText(find.byType(TextField), 'x');
    await tester.tap(find.widgetWithText(FilledButton, 'Clear walkover'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'The next match already has a referee. Remove the referee first.',
      ),
      findsOneWidget,
    );
    expect(find.text('Clear the walkover'), findsOneWidget);
    expect(cleared, isNull);
  });

  testWidgets('a referee on the next match (PL)', (tester) async {
    await _open(
      tester,
      locale: const Locale('pl'),
      answer: const Err(Conflict(ConflictKind.walkoverNextMatchAssigned)),
    );

    await tester.enterText(find.byType(TextField), 'x');
    await tester.tap(find.widgetWithText(FilledButton, 'Cofnij walkower'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Następny mecz ma już przypisanego sędziego. Najpierw usuń sędziego.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the row shows the clear button and calls the hook', (
    tester,
  ) async {
    var taps = 0;
    await pumpApp(
      tester,
      Scaffold(
        body: ListView(
          children: [
            MatchRow(match: _walkover(), onClearWalkover: () => taps++),
          ],
        ),
      ),
      deps: testAppDependencies(),
    );

    await tester.tap(find.byTooltip('Clear walkover'));

    expect(taps, 1);
  });
}
