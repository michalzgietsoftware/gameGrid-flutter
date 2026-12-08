import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/pages/league/add_result_dialog.dart';

import '../../fakes/fake_match_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// Scheduled match, Monday 7 December 2026 10:30 local (the expected text is timezone-free).
Match _match() => Match(
  id: 'm-1',
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: MatchStatus.scheduled,
  homeTeam: const MatchTeam(id: 'a', name: 'Alpha'),
  awayTeam: const MatchTeam(id: 'b', name: 'Bravo'),
);

/// Mounts a button that opens the dialog for [match]; the dialog is opened by a tap.
Future<FakeMatchService> _pump(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  FakeMatchService? service,
  Size size = const Size(800, 1600),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final matches = service ?? FakeMatchService(matches: [_match()]);
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: FilledButton(
            onPressed: () => showAddResultDialog(
              context,
              matches: matches,
              leagueId: 'league-1',
              match: _match(),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
    deps: testAppDependencies(matches: matches),
    locale: locale,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return matches;
}

Finder _field(String key) => find.byKey(ValueKey(key));

/// Scrolls [finder] into view and lets the scroll settle before a tap or text input.
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await _reveal(tester, _field(key));
  await tester.enterText(_field(key), text);
  await tester.pump();
}

/// Moves focus to a field of another row (or anywhere) so the row loses focus.
Future<void> _tapField(WidgetTester tester, String key) async {
  await _reveal(tester, _field(key));
  await tester.tap(_field(key));
  await tester.pump();
}

/// Fills set [n] (1 to 5) with [home] and [away], then leaves the row.
Future<void> _set(WidgetTester tester, int n, int home, int away) async {
  await _type(tester, 'set-$n-home', '$home');
  await _type(tester, 'set-$n-away', '$away');
}

Future<void> _saveButtonTap(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Save'));
  await tester.pumpAndSettle();
}

/// Three-nil win for home: sets 1 to 3, 25:10 each.
Future<void> _threeNil(WidgetTester tester) async {
  for (var n = 1; n <= 3; n++) {
    await _set(tester, n, 25, 10);
  }
  // The last row still has focus; leaving it counts the third set into the lock.
  await _unfocus(tester);
}

/// Removes focus from the current field: the row leaves focus (blur).
Future<void> _unfocus(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
}

bool _enabled(WidgetTester tester, String key) =>
    tester.widget<TextField>(_field(key)).enabled!;

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('phones get a full-screen dialog with title, teams and date', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('Add match result'), findsOneWidget);
    expect(find.text('Alpha vs Bravo'), findsOneWidget);
    expect(find.textContaining('Dec 7, 2026'), findsOneWidget);
    expect(find.text('0 of 5 sets entered'), findsOneWidget);
    for (var n = 1; n <= 5; n++) {
      expect(find.text('Set $n'), findsOneWidget);
      expect(_field('set-$n-home'), findsOneWidget);
      expect(_field('set-$n-away'), findsOneWidget);
    }
    expect(tester.getSize(find.byType(Dialog)).width, 800);
  });

  testWidgets('wide screens get a centred dialog of at most 560 dp', (
    tester,
  ) async {
    await _pump(tester, size: const Size(1200, 900));

    // The Dialog itself fills the insets; its content is capped at 560 dp.
    final content = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(SingleChildScrollView),
    );
    expect(tester.getSize(content).width, lessThanOrEqualTo(560));
  });

  testWidgets('Save stays disabled until the match is valid', (tester) async {
    await _pump(tester);

    FilledButton save() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'));
    expect(save().onPressed, isNull);

    await _set(tester, 1, 25, 20);
    await _set(tester, 2, 20, 25);
    await _set(tester, 3, 25, 20);
    await _tapField(tester, 'set-4-home');
    expect(save().onPressed, isNull);

    await _set(tester, 4, 20, 25);
    await _set(tester, 5, 15, 10);
    await _tapField(tester, 'set-4-home');
    expect(find.text('3 of 5 sets entered'), findsNothing);
    expect(find.text('5 of 5 sets entered'), findsOneWidget);
    expect(save().onPressed, isNotNull);
  });

  testWidgets(
    'blur autofills the opponent of 24 with 26 when focus leaves the row',
    (tester) async {
      await _pump(tester);

      await _type(tester, 'set-1-home', '24');
      // Moving to the other field of the same row is not a blur.
      await _tapField(tester, 'set-1-away');
      expect(
        tester.widget<TextField>(_field('set-1-away')).controller!.text,
        '',
      );

      await _tapField(tester, 'set-2-home');
      expect(
        tester.widget<TextField>(_field('set-1-away')).controller!.text,
        '26',
      );
      expect(find.text('1 of 5 sets entered'), findsOneWidget);
    },
  );

  testWidgets('3:0 disables every input; clear on a filled set re-enables', (
    tester,
  ) async {
    await _pump(tester);
    await _threeNil(tester);

    bool enabled(String key) => tester.widget<TextField>(_field(key)).enabled!;
    expect(enabled('set-4-home'), isFalse);
    expect(enabled('set-5-away'), isFalse);
    expect(enabled('set-1-home'), isFalse);

    await _reveal(tester, find.byTooltip('Clear set 3'));
    await tester.tap(find.byTooltip('Clear set 3'));
    await tester.pump();

    expect(enabled('set-4-home'), isTrue);
    expect(enabled('set-5-away'), isTrue);
    expect(find.text('2 of 5 sets entered'), findsOneWidget);
    expect(find.text('2 : 0'), findsOneWidget);
  });

  testWidgets('a set error is hidden while its row has focus', (tester) async {
    await _pump(tester);

    await _type(tester, 'set-1-home', '25');
    await _type(tester, 'set-1-away', '25');
    expect(find.text('Scores must be different.'), findsNothing);

    await _tapField(tester, 'set-2-home');
    expect(find.text('Scores must be different.'), findsOneWidget);
  });

  testWidgets('a valid 3:0 saves, closes the dialog and shows the snackbar', (
    tester,
  ) async {
    final service = await _pump(tester);
    await _threeNil(tester);

    await _saveButtonTap(tester);

    expect(find.text('Add match result'), findsNothing);
    expect(find.text('Match result saved successfully!'), findsOneWidget);
    expect(service.recorder.countOf('submitResult'), 1);
  });

  testWidgets('a failed save keeps the dialog open with the mapped message', (
    tester,
  ) async {
    final service = FakeMatchService(matches: [_match()])
      ..submitResultResult = const Err(Network());
    await _pump(tester, service: service);
    await _threeNil(tester);

    await _saveButtonTap(tester);

    expect(find.text('Add match result'), findsOneWidget);
    expect(
      find.text('Connection error. Check your internet connection.'),
      findsOneWidget,
    );
    expect(find.text('Match result saved successfully!'), findsNothing);
  });

  testWidgets('Polish labels render', (tester) async {
    await _pump(tester, locale: const Locale('pl'));

    expect(find.text('Dodaj wynik meczu'), findsOneWidget);
    expect(find.text('Zapisz'), findsOneWidget);
    expect(find.text('Anuluj'), findsOneWidget);
    expect(find.text('Wpisano 0 z 5 setów'), findsOneWidget);
    expect(find.text('Set 2'), findsOneWidget);
  });

  testWidgets('at 320 dp and text scale 2 Save and Cancel are reachable', (
    tester,
  ) async {
    await _pump(tester, size: const Size(320, 640), textScale: 2);

    final save = tester.getRect(find.widgetWithText(FilledButton, 'Save'));
    final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    expect(save.bottom, lessThanOrEqualTo(640));
    expect(cancel.bottom, lessThanOrEqualTo(640));
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Add match result'), findsNothing);
  });

  testWidgets(
    'a deciding set typed digit by digit locks only once it is valid and blurred',
    (tester) async {
      await _pump(tester);
      await _set(tester, 1, 25, 10);
      await _set(tester, 2, 25, 10);

      await _type(tester, 'set-3-home', '25');
      await _type(
        tester,
        'set-3-away',
        '2',
      ); // 25:2 is valid, but the row has focus
      expect(_enabled(tester, 'set-3-away'), isTrue);
      expect(_enabled(tester, 'set-4-home'), isTrue);

      await _type(tester, 'set-3-away', '20');
      expect(_enabled(tester, 'set-3-away'), isTrue);
      expect(_enabled(tester, 'set-4-home'), isTrue);

      await _unfocus(tester);
      expect(_enabled(tester, 'set-4-home'), isFalse);
      expect(_enabled(tester, 'set-3-away'), isFalse);
      expect(find.text('Clear a set to edit'), findsOneWidget);
    },
  );

  testWidgets('the locked hint is shown only while the inputs are locked', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Clear a set to edit'), findsNothing);

    await _threeNil(tester);
    expect(find.text('Clear a set to edit'), findsOneWidget);

    await _reveal(tester, find.byTooltip('Clear set 3'));
    await tester.tap(find.byTooltip('Clear set 3'));
    await tester.pump();
    expect(find.text('Clear a set to edit'), findsNothing);
  });

  testWidgets('the hint says why Save is off once one set is filled', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('At least 3 sets must be filled.'), findsNothing);

    await _set(tester, 1, 25, 20);
    await _unfocus(tester);

    expect(find.text('At least 3 sets must be filled.'), findsOneWidget);
    expect(find.text('Scores must be different.'), findsNothing);
  });
}
