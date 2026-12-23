import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/pages/match/match_centre.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// A live match: started and still SCHEDULED, so the live centre shows.
Match _liveMatch() => Match(
  id: 'm-1',
  scheduledAt: DateTime.utc(2026, 12, 20, 18),
  status: MatchStatus.scheduled,
  homeTeam: const MatchTeam(id: 't-1', name: 'Home'),
  awayTeam: const MatchTeam(id: 't-2', name: 'Away'),
  startedAt: DateTime.utc(2026, 12, 20, 18),
);

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'public live match with a pending result shows awaiting confirmation at 320 dp and text scale 2',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpApp(
        tester,
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 144,
                child: MatchCentre(
                  match: _liveMatch(),
                  awaitingConfirmation: true,
                ),
              ),
            ),
          ),
        ),
        deps: testAppDependencies(),
      );

      expect(find.text('Awaiting confirmation'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('no awaiting label without a pending result', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: Center(child: MatchCentre(match: _liveMatch())),
      ),
      deps: testAppDependencies(),
    );

    expect(find.text('Awaiting confirmation'), findsNothing);
  });
}
