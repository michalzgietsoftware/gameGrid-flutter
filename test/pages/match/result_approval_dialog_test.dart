import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/result_proposal.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/pages/match/result_approval_dialog.dart';

import '../../fakes/fake_match_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

Match _match() => Match(
  id: 'm-1',
  scheduledAt: DateTime.utc(2026, 12, 20, 18),
  status: MatchStatus.scheduled,
  homeTeam: const MatchTeam(id: 't-1', name: 'Gdańskie Wiewiórki Academy'),
  awayTeam: const MatchTeam(id: 't-2', name: 'Blue Foxes Junior Team Long'),
);

ResultProposal _proposal({String? name = 'Ann Referee'}) => ResultProposal(
  homeScore: 3,
  awayScore: 1,
  setScores: const SetScores(
    sets: [
      SetScore(home: 25, away: 20),
      SetScore(home: 25, away: 22),
      SetScore(home: 20, away: 25),
      SetScore(home: 25, away: 18),
    ],
  ),
  submittedAt: DateTime.utc(2026, 12, 20, 18),
  refereeName: name,
);

/// A page with one button that runs [reviewPendingResult] and records its answer in [outcome].
Future<void> _pumpReview(
  WidgetTester tester,
  FakeMatchService matches, {
  required List<bool> outcome,
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () async {
              final saved = await reviewPendingResult(
                context,
                matches: matches,
                leagueId: 'league-1',
                match: _match(),
              );
              outcome.add(saved);
            },
            child: const Text('open review'),
          ),
        ),
      ),
    ),
    deps: testAppDependencies(),
  );
  await tester.tap(find.text('open review'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'approval dialog fits at 320 dp and text scale 2 (referee line, score, reason, actions)',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final matches = FakeMatchService(matches: [_match()])
        ..proposalResult = Ok(_proposal());
      final outcome = <bool>[];
      await pumpApp(
        tester,
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async => outcome.add(
                    await reviewPendingResult(
                      context,
                      matches: matches,
                      leagueId: 'league-1',
                      match: _match(),
                    ),
                  ),
                  child: const Text('open review'),
                ),
              ),
            ),
          ),
        ),
        deps: testAppDependencies(),
      );
      await tester.tap(find.text('open review'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Result from referee Ann Referee'),
        findsOneWidget,
      );
      expect(find.text('Approve result'), findsOneWidget);
      expect(find.text('Reject'), findsOneWidget);
      expect(find.text('Reason (optional)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'approve closes the dialog with a saved result and calls the service once',
    (tester) async {
      final matches = FakeMatchService(matches: [_match()])
        ..proposalResult = Ok(_proposal());
      final outcome = <bool>[];
      await _pumpReview(tester, matches, outcome: outcome);

      await tester.tap(find.text('Approve result'));
      await tester.pumpAndSettle();

      expect(outcome, [true]);
      expect(matches.recorder.countOf('approveProposal'), 1);
      expect(find.text('Approve result'), findsNothing);
    },
  );

  testWidgets(
    'reject sends the reason, shows the enter-manually text and offers the result dialog',
    (tester) async {
      final matches = FakeMatchService(matches: [_match()])
        ..proposalResult = Ok(_proposal());
      final outcome = <bool>[];
      await _pumpReview(tester, matches, outcome: outcome);

      await tester.enterText(find.byType(TextField), 'wrong set');
      await tester.tap(find.text('Reject'));
      await tester.pumpAndSettle();

      expect(matches.recorder.calls.last.args, ['m-1', 'wrong set']);
      expect(
        find.text('Result rejected. Enter the correct result.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a pending result that was already decided shows the not-pending text and no actions work',
    (tester) async {
      final matches = FakeMatchService(matches: [_match()]);
      final outcome = <bool>[];
      await _pumpReview(tester, matches, outcome: outcome);

      expect(
        find.text('This result is no longer waiting for approval.'),
        findsOneWidget,
      );
      final approve = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Approve result'),
      );
      expect(approve.onPressed, isNull);
    },
  );
}
