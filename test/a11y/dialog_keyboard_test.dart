import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/pages/dashboard/create_league_dialog.dart';
import 'package:game_grid/pages/league/add_result_dialog.dart';

import '../fakes/fake_league_service.dart';
import '../fakes/fake_match_service.dart';
import '../fakes/fake_team_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/pump_app.dart';
import '../helpers/team_dialog_helpers.dart';
import '../helpers/test_dependencies.dart';

/// Keyboard behaviour of the dialogs (S51): Escape closes, Enter submits a form, and the focus
/// starts inside the dialog (the web focus trap of a modal route). Login and Enter in the
/// create-league season field are covered by their own page tests.
Match _scheduledMatch() => Match(
  id: 'm-1',
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: MatchStatus.scheduled,
  homeTeam: const MatchTeam(id: 'a', name: 'Alpha'),
  awayTeam: const MatchTeam(id: 'b', name: 'Bravo'),
);

/// True when the focus sits in the topmost route, which is the dialog that was just opened. The
/// route's own focus scope wraps the dialog, so a widget-type ancestor check would not do.
bool _focusInTopRoute() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  return ModalRoute.of(context)?.isCurrent ?? false;
}

void _wideView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(loadBundledRoboto);

  group('team dialog', () {
    testWidgets('Escape closes it', (tester) async {
      _wideView(tester);
      final fake = FakeTeamService();
      await pumpHost(tester, fake: fake);
      await openDialog(tester);
      expect(find.text('Add new team'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text('Add new team'), findsNothing);
    });

    testWidgets('focus starts inside the dialog', (tester) async {
      _wideView(tester);
      await pumpHost(tester, fake: FakeTeamService());
      await openDialog(tester);
      await tester.pump();

      expect(_focusInTopRoute(), isTrue);
    });

    testWidgets('Enter moves from the name to the logo field, then submits', (
      tester,
    ) async {
      _wideView(tester);
      await pumpHost(tester, fake: FakeTeamService());
      await openDialog(tester);

      // The name field is "next" (the logo is optional), so Enter there does not save yet.
      await tester.enterText(field('Team Name'), 'Red Hawks');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(find.text('Add new team'), findsOneWidget);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.text('Add new team'), findsNothing);
      expect(find.text('Red Hawks'), findsOneWidget);
    });
  });

  group('create league dialog', () {
    testWidgets('Escape closes it and focus starts inside', (tester) async {
      _wideView(tester);
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showCreateLeague(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        deps: testAppDependencies(leagues: FakeLeagueService()),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(_focusInTopRoute(), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text('Create New League'), findsNothing);
    });
  });

  group('add result dialog', () {
    testWidgets('Escape closes it and focus starts inside', (tester) async {
      _wideView(tester);
      final matches = FakeMatchService(matches: [_scheduledMatch()]);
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
                  match: _scheduledMatch(),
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
      expect(_focusInTopRoute(), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text('Set 1'), findsNothing);
    });
  });
}
