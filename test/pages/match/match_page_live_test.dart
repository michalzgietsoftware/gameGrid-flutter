import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_live.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../fakes/fake_match_live_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../helpers/bundled_fonts.dart';
import 'match_page_harness.dart';

const _refereeHint =
    'The match has started, the referee code is no longer needed';
const _abortLabel = 'Cancel live match';

/// Set 2 in play, set 1 won 25:20 by home.
MatchLive _liveRow() => MatchLive(
  matchId: matchPageId,
  rev: 5,
  homeIsTeamA: true,
  currentSet: 2,
  homePoints: 12,
  awayPoints: 10,
  homeSets: 1,
  awaySets: 0,
  completedSets: const [SetScore(home: 25, away: 20)],
  serving: ServingSide.home,
  updatedAt: DateTime.utc(2026, 12, 8, 17, 5),
);

/// Start time of the live fixtures (a match with `started_at` set).
final _started = DateTime.utc(2026, 12, 7, 10, 31);

void main() {
  setUpAll(loadBundledRoboto);

  group('MatchPage live match (S86)', () {
    testWidgets(
      'a live match shows the badge, sets, set in play, points and labels',
      (tester) async {
        final live = FakeMatchLiveService()..liveResult = Ok(_liveRow());
        await pumpMatchPage(
          tester,
          detail: matchDetailFixture(startedAt: _started),
          matchLive: live,
        );

        expect(find.text('Live'), findsOneWidget);
        expect(find.text('1:0'), findsOneWidget);
        expect(find.text('Set 2'), findsOneWidget);
        expect(find.text('12:10'), findsOneWidget);
        expect(find.text('25:20'), findsOneWidget);
        expect(find.text('Referee assigned'), findsOneWidget);
        expect(find.text('Statistics available'), findsNothing);
      },
    );

    testWidgets('statistics available is shown when the referee flagged it', (
      tester,
    ) async {
      final live = FakeMatchLiveService()..liveResult = Ok(_liveRow());
      await pumpMatchPage(
        tester,
        detail: matchDetailFixture(
          startedAt: _started,
          statsStatus: MatchStatsStatus.available,
        ),
        matchLive: live,
      );

      expect(find.text('Statistics available'), findsOneWidget);
    });

    testWidgets(
      'an anonymous visitor sees the live score but no owner controls',
      (tester) async {
        final live = FakeMatchLiveService()..liveResult = Ok(_liveRow());
        await pumpMatchPage(
          tester,
          detail: matchDetailFixture(startedAt: _started),
          matchLive: live,
        );

        expect(find.text('Live'), findsOneWidget);
        expect(find.text(_abortLabel), findsNothing);
        expect(find.text('Show referee QR'), findsNothing);
        expect(find.text(_refereeHint), findsNothing);
        expect(find.byType(QrImageView), findsNothing);
      },
    );

    testWidgets(
      'the owner of a live match sees the hint and the cancel button, no referee code',
      (tester) async {
        final live = FakeMatchLiveService()..liveResult = Ok(_liveRow());
        await pumpMatchPage(
          tester,
          signedIn: matchOwner,
          siteUrl: matchSiteUrl,
          detail: matchDetailFixture(startedAt: _started),
          matchLive: live,
        );

        expect(find.text(_refereeHint), findsOneWidget);
        expect(find.text('Show referee QR'), findsNothing);
        expect(find.text(_abortLabel), findsOneWidget);
      },
    );

    testWidgets(
      'a FINISHED match that was started shows the hint and no live badge',
      (tester) async {
        await pumpMatchPage(
          tester,
          signedIn: matchOwner,
          siteUrl: matchSiteUrl,
          detail: matchDetailFixture(
            status: MatchStatus.finished,
            startedAt: _started,
          ),
        );

        expect(find.text('Live'), findsNothing);
        expect(find.text('FINISHED'), findsOneWidget);
        expect(find.text(_refereeHint), findsOneWidget);
        expect(find.text(_abortLabel), findsNothing);
      },
    );

    testWidgets('a FINISHED match that never started shows no hint', (
      tester,
    ) async {
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        detail: matchDetailFixture(status: MatchStatus.finished),
      );

      expect(find.text(_refereeHint), findsNothing);
    });

    testWidgets(
      'a scheduled match turns live on a poll tick without reloading the page',
      (tester) async {
        final matches = FakeMatchService();
        final live = FakeMatchLiveService();
        await pumpMatchPage(tester, matches: matches, matchLive: live);
        expect(find.text('Live'), findsNothing);
        expect(find.text('SCHEDULED'), findsOneWidget);

        matches.detailResult = Ok(matchDetailFixture(startedAt: _started));
        live.liveResult = Ok(_liveRow());
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();

        expect(find.text('Live'), findsOneWidget);
        expect(find.text('1:0'), findsOneWidget);
      },
    );

    testWidgets('the owner cancels a live match after confirming', (
      tester,
    ) async {
      final live = FakeMatchLiveService()..liveResult = Ok(_liveRow());
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        detail: matchDetailFixture(startedAt: _started),
        matchLive: live,
      );

      await tester.ensureVisible(find.text(_abortLabel));
      await tester.tap(find.text(_abortLabel));
      await tester.pumpAndSettle();
      expect(
        find.text('Return this match to scheduled? Live data is removed.'),
        findsOneWidget,
      );
      // The dialog title and its confirm button share the label; the button comes last.
      await tester.tap(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.text(_abortLabel),
            )
            .last,
      );
      await tester.pumpAndSettle();

      expect(live.recorder.countOf('abortLiveMatch'), 1);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('cancelling the dialog keeps the live match', (tester) async {
      final live = FakeMatchLiveService()..liveResult = Ok(_liveRow());
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        detail: matchDetailFixture(startedAt: _started),
        matchLive: live,
      );

      await tester.ensureVisible(find.text(_abortLabel));
      await tester.tap(find.text(_abortLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(live.recorder.countOf('abortLiveMatch'), 0);
      expect(find.text('Live'), findsOneWidget);
    });

    testWidgets(
      'a live page with the owner controls lays out at 320 dp and text scale 2',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final live = FakeMatchLiveService()..liveResult = Ok(_liveRow());

        await pumpMatchPage(
          tester,
          signedIn: matchOwner,
          siteUrl: matchSiteUrl,
          detail: matchDetailFixture(
            startedAt: _started,
            statsStatus: MatchStatsStatus.available,
          ),
          matchLive: live,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Live'), findsOneWidget);
      },
    );
  });
}
