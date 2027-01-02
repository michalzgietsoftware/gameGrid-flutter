import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/pages/league/match_row.dart';
import 'package:game_grid/pages/match/match_centre.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

Match _match({required bool walkover}) => Match(
  id: 'm-1',
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: MatchStatus.finished,
  homeTeam: const MatchTeam(id: 't-1', name: 'Red Hawks'),
  awayTeam: const MatchTeam(id: 't-2', name: 'Blue Foxes'),
  homeScore: 3,
  awayScore: 0,
  walkover: walkover,
);

/// The "w.o." badge (S160) in the schedule row (also the read-only public league page) and in the match
/// centre (the match page and the public match page are the same page, S43).
void main() {
  setUpAll(loadBundledRoboto);

  for (final (locale, label) in [
    (const Locale('en'), 'w.o.'),
    (const Locale('pl'), 'w.o.'),
  ]) {
    testWidgets(
      'the match row shows the badge for a walkover (${locale.languageCode})',
      (tester) async {
        await pumpApp(
          tester,
          Scaffold(
            body: ListView(children: [MatchRow(match: _match(walkover: true))]),
          ),
          deps: testAppDependencies(),
          locale: locale,
        );

        expect(find.text(label), findsOneWidget);
      },
    );

    testWidgets(
      'the read-only match row of the public league page shows it (${locale.languageCode})',
      (tester) async {
        await pumpApp(
          tester,
          Scaffold(
            body: ListView(
              children: [
                MatchRow(match: _match(walkover: true), readOnly: true),
              ],
            ),
          ),
          deps: testAppDependencies(),
          locale: locale,
        );

        expect(find.text(label), findsOneWidget);
      },
    );

    testWidgets(
      'the match centre shows the badge under the score (${locale.languageCode})',
      (tester) async {
        await pumpApp(
          tester,
          Scaffold(
            body: Center(child: MatchCentre(match: _match(walkover: true))),
          ),
          deps: testAppDependencies(),
          locale: locale,
        );

        expect(find.text('3:0'), findsOneWidget);
        expect(find.text(label), findsOneWidget);
      },
    );
  }

  testWidgets('no badge for a regular result', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: Column(
          children: [
            MatchRow(match: _match(walkover: false)),
            MatchCentre(match: _match(walkover: false)),
          ],
        ),
      ),
      deps: testAppDependencies(),
    );

    expect(find.text('w.o.'), findsNothing);
  });

  test(
    'Match.fromJson reads walkover (default false) and toJson writes it',
    () {
      final row = {
        'id': 'm-1',
        'scheduled_at': '2026-12-07T10:30:00+00:00',
        'status': 'FINISHED',
        'home_score': 3,
        'away_score': 0,
        'set_scores': null,
        'started_at': null,
        'stats_status': 'none',
        'home_team': {'id': 't-1', 'name': 'A', 'logo_url': null},
        'away_team': {'id': 't-2', 'name': 'B', 'logo_url': null},
      };
      expect(Match.fromJson(row).walkover, isFalse);
      expect(Match.fromJson({...row, 'walkover': true}).walkover, isTrue);
      expect(
        Match.fromJson({...row, 'walkover': true}).toJson()['walkover'],
        isTrue,
      );
    },
  );
}
