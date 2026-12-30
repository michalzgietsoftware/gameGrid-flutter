import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/pages/match/match_centre.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// S168: the finished score is the biggest text of the centre column, and the set chips share one row.
Match _finished() => Match(
  id: 'm-1',
  scheduledAt: DateTime.utc(2026, 12, 20, 18),
  status: MatchStatus.finished,
  homeTeam: const MatchTeam(id: 't-1', name: 'Home'),
  awayTeam: const MatchTeam(id: 't-2', name: 'Away'),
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
  setUpAll(loadBundledRoboto);

  testWidgets(
    'the finished score uses displayLarge, bigger than displaySmall and a title',
    (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Center(child: MatchCentre(match: _finished())),
        ),
        deps: testAppDependencies(),
      );

      final context = tester.element(find.byType(MatchCentre));
      final theme = Theme.of(context).textTheme;
      final score = tester.widget<Text>(find.text('2:1'));
      expect(score.style?.fontSize, theme.displayLarge?.fontSize);
      expect(
        score.style!.fontSize!,
        greaterThan(theme.displaySmall!.fontSize!),
      );
      expect(score.style!.fontSize!, greaterThan(theme.titleLarge!.fontSize!));
    },
  );

  testWidgets('three set chips sit in one row in a 240 dp column', (
    tester,
  ) async {
    await pumpApp(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox(width: 240, child: MatchCentre(match: _finished())),
        ),
      ),
      deps: testAppDependencies(),
    );

    final tops = [
      for (final text in ['25:20', '18:25', '25:18'])
        tester.getTopLeft(find.text(text)).dy,
    ];
    expect(tops.toSet(), hasLength(1));
    expect(tester.takeException(), isNull);
  });
}
