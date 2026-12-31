import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_list_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/pages/league/match_row.dart';
import 'package:game_grid/pages/league/walkover_dialog.dart';

import '../../fakes/fake_match_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

Match _match({bool walkover = false}) => Match(
  id: 'm-1',
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: walkover ? MatchStatus.finished : MatchStatus.scheduled,
  homeTeam: const MatchTeam(id: 't-1', name: 'Red Hawks'),
  awayTeam: const MatchTeam(id: 't-2', name: 'Blue Foxes'),
  homeScore: walkover ? 3 : null,
  awayScore: walkover ? 0 : null,
  walkover: walkover,
);

/// A page with a button that opens the dialog; [opened] receives the dialog's result.
Future<FakeMatchService> _open(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  Result<int> rules = const Ok<int>(3),
  Result<Match>? answer,
  void Function(bool)? opened,
}) async {
  final service = FakeMatchService(matches: [_match()])
    ..walkoverResult = answer
    ..setsToWinResult = rules;
  final schedule = ScheduleListController(service, 'league-1');
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            final saved = await showWalkoverDialog(
              context,
              schedule: schedule,
              match: _match(),
            );
            opened?.call(saved);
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

  testWidgets(
    'shows the title, both teams and a disabled confirm until a winner is chosen (EN)',
    (tester) async {
      await _open(tester);

      expect(find.text('Record a walkover'), findsOneWidget);
      expect(find.text('Team that wins'), findsOneWidget);
      expect(find.text('Red Hawks'), findsOneWidget);
      expect(find.text('Blue Foxes'), findsOneWidget);
      final confirm = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Walkover'),
      );
      expect(confirm.onPressed, isNull);
      expect(find.textContaining('every set 25:0'), findsNothing);
    },
  );

  testWidgets(
    'best of 5: the home winner reads 3:0, the away winner 0:3 (EN)',
    (tester) async {
      final service = await _open(tester);

      expect(service.recorder.calls.single.method, 'setsToWin');
      expect(service.recorder.calls.single.args, ['m-1']);
      await tester.tap(find.text('Red Hawks'));
      await tester.pump();
      expect(
        find.text('The match ends 3:0 for Red Hawks, every set 25:0.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Blue Foxes'));
      await tester.pump();
      expect(
        find.text('The match ends 0:3 for Blue Foxes, every set 25:0.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('best of 3: the text reads 2:0', (tester) async {
    await _open(tester, rules: const Ok<int>(2));

    await tester.tap(find.text('Red Hawks'));
    await tester.pump();
    expect(
      find.text('The match ends 2:0 for Red Hawks, every set 25:0.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Blue Foxes'));
    await tester.pump();
    expect(
      find.text('The match ends 0:2 for Blue Foxes, every set 25:0.'),
      findsOneWidget,
    );
  });

  testWidgets('rules that cannot be read: the text has no score (EN)', (
    tester,
  ) async {
    await _open(tester, rules: const Err(Forbidden()));

    await tester.tap(find.text('Red Hawks'));
    await tester.pump();

    expect(
      find.text('The match ends as a walkover for Red Hawks, every set 25:0.'),
      findsOneWidget,
    );
  });

  testWidgets('rules that cannot be read: the text has no score (PL)', (
    tester,
  ) async {
    await _open(
      tester,
      locale: const Locale('pl'),
      rules: const Err(Forbidden()),
    );

    await tester.tap(find.text('Red Hawks'));
    await tester.pump();

    expect(
      find.text(
        'Mecz kończy się walkowerem dla drużyny Red Hawks, każdy set 25:0.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Polish texts', (tester) async {
    await _open(tester, locale: const Locale('pl'));

    expect(find.text('Wpisz walkower'), findsOneWidget);
    expect(find.text('Drużyna, która wygrywa'), findsOneWidget);
    await tester.tap(find.text('Red Hawks'));
    await tester.pump();
    expect(
      find.text(
        'Mecz kończy się wynikiem 3:0 dla drużyny Red Hawks, każdy set 25:0.',
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Walkower'), findsOneWidget);
  });

  testWidgets(
    'confirm records the walkover for the chosen team and closes with true',
    (tester) async {
      bool? saved;
      final service = await _open(tester, opened: (v) => saved = v);

      await tester.tap(find.text('Blue Foxes'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Walkover'));
      await tester.pumpAndSettle();

      final call = service.recorder.calls.last;
      expect(call.method, 'recordWalkover');
      expect(call.args, ['m-1', 't-2']);
      expect(saved, isTrue);
      expect(find.text('Record a walkover'), findsNothing);
      expect(find.text('Match result saved successfully!'), findsOneWidget);
    },
  );

  testWidgets('Cancel closes with false and records nothing', (tester) async {
    bool? saved;
    final service = await _open(tester, opened: (v) => saved = v);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(saved, isFalse);
    expect(service.recorder.calls.map((c) => c.method), ['setsToWin']);
  });

  testWidgets(
    'a started match keeps the dialog open with the message inline (EN)',
    (tester) async {
      bool? saved;
      await _open(
        tester,
        answer: const Err(Conflict(ConflictKind.matchAlreadyStarted)),
        opened: (v) => saved = v,
      );

      await tester.tap(find.text('Red Hawks'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Walkover'));
      await tester.pumpAndSettle();

      expect(find.text('This match has already started.'), findsOneWidget);
      expect(find.text('Record a walkover'), findsOneWidget);
      expect(saved, isNull);
    },
  );

  testWidgets('a started match message in Polish', (tester) async {
    await _open(
      tester,
      locale: const Locale('pl'),
      answer: const Err(Conflict(ConflictKind.matchAlreadyStarted)),
    );

    await tester.tap(find.text('Red Hawks'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Walkower'));
    await tester.pumpAndSettle();

    expect(find.text('Ten mecz już się rozpoczął.'), findsOneWidget);
  });

  testWidgets('the schedule row shows the walkover button and calls the hook', (
    tester,
  ) async {
    var taps = 0;
    await pumpApp(
      tester,
      Scaffold(
        body: ListView(
          children: [MatchRow(match: _match(), onWalkover: () => taps++)],
        ),
      ),
      deps: testAppDependencies(),
    );

    await tester.tap(find.byTooltip('Walkover'));

    expect(taps, 1);
  });

  testWidgets('no walkover button without the hook', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: ListView(children: [MatchRow(match: _match())]),
      ),
      deps: testAppDependencies(),
    );

    expect(find.byTooltip('Walkover'), findsNothing);
  });
}
