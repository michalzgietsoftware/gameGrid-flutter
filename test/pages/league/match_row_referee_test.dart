import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/pages/league/match_row.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

Match _match() => Match(
  id: 'm-1',
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: MatchStatus.scheduled,
  homeTeam: const MatchTeam(
    id: 't-1',
    name: 'Gdańskie Wiewiórki Volleyball Club Academy',
  ),
  awayTeam: const MatchTeam(
    id: 't-2',
    name: 'Blue Foxes Junior Team Academy Long',
  ),
);

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'schedule row with a referee avatar and picker fits at 320 dp and text scale 2',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();

      await pumpApp(
        tester,
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: ListView(
              children: [
                MatchRow(
                  match: _match(),
                  referee: const MatchReferee(
                    matchId: 'm-1',
                    userId: 'r-1',
                    status: RefereeStatus.pending,
                    displayName: 'Ann',
                  ),
                  onReferee: () {},
                ),
              ],
            ),
          ),
        ),
        deps: testAppDependencies(),
      );

      expect(find.bySemanticsLabel('Waiting for confirmation'), findsOneWidget);
      expect(find.byTooltip('Assign referee'), findsOneWidget);
      expect(tester.takeException(), isNull);
      handle.dispose();
    },
  );
}
