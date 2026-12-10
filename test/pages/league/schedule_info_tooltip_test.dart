import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/pages/league/schedule_info_tooltip.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

const _enTitle = 'Circle method';
const _enBody =
    'Each team plays every other team twice (home and away). Teams rotate in a '
    'circle so home/away is balanced across rounds.';

Future<void> _pump(WidgetTester tester, {Locale locale = const Locale('en')}) {
  return pumpApp(
    tester,
    const Scaffold(body: Center(child: ScheduleInfoTooltip())),
    deps: testAppDependencies(),
    locale: locale,
  );
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'the info button is labelled by its tooltip (read by screen readers)',
    (tester) async {
      await _pump(tester);

      expect(find.byTooltip(_enTitle), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets('tap opens the explanation dialog and Close dismisses it', (
    tester,
  ) async {
    await _pump(tester);

    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text(_enTitle), findsWidgets);
    expect(find.text(_enBody), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('keyboard: focus the button and press Enter opens the dialog', (
    tester,
  ) async {
    await _pump(tester);

    // Tab moves focus to the only focusable control; Enter must then activate it.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text(_enBody), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Polish texts in the dialog and the label', (tester) async {
    await _pump(tester, locale: const Locale('pl'));

    expect(find.byTooltip('Metoda kołowa'), findsOneWidget);
    await tester.tap(find.byType(IconButton));
    await tester.pumpAndSettle();

    expect(find.text('Metoda kołowa'), findsWidgets);
    expect(
      find.text(
        'Każda drużyna gra z każdą inną dwa razy (dom i wyjazd). Drużyny rotują '
        'w kole, aby równomiernie rozkładać mecze u siebie i na wyjeździe.',
      ),
      findsOneWidget,
    );
    expect(find.text('Zamknij'), findsOneWidget);
  });
}
