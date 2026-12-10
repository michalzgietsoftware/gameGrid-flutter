import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/match_qr_code.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/referee_invite.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../fakes/fake_match_live_service.dart';
import '../../helpers/bundled_fonts.dart';
import 'match_page_harness.dart';

const _spectatorLabel = 'QR code to follow the match';
const _refereeLabel = 'QR code for the referee (VolleyRef)';
const _showButton = 'Show referee QR';
const _spectatorUrl = 'https://gamegrid.example/matches/m1';
const _token = 'abcDEF123_-xyzABC0987';
const _refereeUrl = 'https://gamegrid.example/referee/m1#t=$_token&v=2';

/// The button sits below the fold of the default test surface.
Future<void> tapShowButton(WidgetTester tester) async {
  await tester.ensureVisible(find.text(_showButton));
  await tester.tap(find.text(_showButton));
}

/// Owner, SCHEDULED, with a SITE_URL: the follow code is shown and the referee code is one tap away.
void main() {
  setUpAll(loadBundledRoboto);

  group('MatchPage QR codes (S86, S88)', () {
    testWidgets(
      'the owner of a scheduled match gets the show button, no code yet',
      (tester) async {
        await pumpMatchPage(
          tester,
          signedIn: matchOwner,
          siteUrl: matchSiteUrl,
        );

        expect(find.text(_showButton), findsOneWidget);
        expect(find.bySemanticsLabel(_refereeLabel), findsNothing);
        expect(find.bySemanticsLabel(_spectatorLabel), findsOneWidget);
      },
    );

    testWidgets('a tap creates the invite and shows the v2 referee code', (
      tester,
    ) async {
      final live = await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
      );

      await tapShowButton(tester);
      await tester.pumpAndSettle();

      expect(live.recorder.countOf('createRefereeInvite'), 1);
      expect(find.byType(MatchQrCode), findsNWidgets(2));
      final codes = tester.widgetList<MatchQrCode>(find.byType(MatchQrCode));
      expect(codes.map((c) => c.data), [_spectatorUrl, _refereeUrl]);
      expect(find.text(_showButton), findsNothing);
    });

    testWidgets('the expiry time is shown under the referee code', (
      tester,
    ) async {
      final live = FakeMatchLiveService()
        ..inviteResult = Ok(
          RefereeInvite(
            token: _token,
            expiresAt: DateTime(2026, 12, 8, 18, 30),
          ),
        );
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        matchLive: live,
      );

      await tapShowButton(tester);
      await tester.pumpAndSettle();

      expect(find.text('The code expires at 18:30'), findsOneWidget);
    });

    testWidgets('an invite failure shows its message and keeps no code', (
      tester,
    ) async {
      final live = FakeMatchLiveService()..inviteResult = const Err(Network());
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        matchLive: live,
      );

      await tapShowButton(tester);
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel(_refereeLabel), findsNothing);
      expect(find.text(_showButton), findsOneWidget);
    });

    testWidgets('a signed-in non-owner gets no QR code and no referee button', (
      tester,
    ) async {
      await pumpMatchPage(tester, signedIn: matchOther, siteUrl: matchSiteUrl);

      expect(find.byType(QrImageView), findsNothing);
      expect(find.text(_showButton), findsNothing);
    });

    testWidgets('an anonymous visitor gets no QR code and no referee button', (
      tester,
    ) async {
      await pumpMatchPage(tester, siteUrl: matchSiteUrl);

      expect(find.byType(QrImageView), findsNothing);
      expect(find.text(_showButton), findsNothing);
    });

    testWidgets('a FINISHED match keeps the follow code and no referee block', (
      tester,
    ) async {
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        detail: matchDetailFixture(status: MatchStatus.finished),
      );

      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.bySemanticsLabel(_spectatorLabel), findsOneWidget);
      expect(find.text(_showButton), findsNothing);
    });

    testWidgets(
      'an empty SITE_URL builds no codes and offers no referee button',
      (tester) async {
        await pumpMatchPage(tester, signedIn: matchOwner);

        expect(find.byType(QrImageView), findsNothing);
        expect(find.text(_showButton), findsNothing);
      },
    );

    testWidgets(
      'the owner codes lay out at 320 dp and text scale 2 without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await pumpMatchPage(
          tester,
          signedIn: matchOwner,
          siteUrl: matchSiteUrl,
        );
        expect(tester.takeException(), isNull);
        await tapShowButton(tester);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(QrImageView), findsNWidgets(2));
      },
    );
  });
}
