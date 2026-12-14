import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/qr_actions.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/referee_invite.dart';

import '../../fakes/fake_file_download_service.dart';
import '../../fakes/fake_match_live_service.dart';
import '../../helpers/bundled_fonts.dart';
import 'match_page_harness.dart';

/// S116 on the match page: Download PNG and Print under the spectator QR for the owner of a public,
/// non-archived league; never under the referee QR; nothing for private, archived, non-owners,
/// anonymous visitors, an empty SITE_URL or a platform without file downloads.
const _spectatorLabel = 'QR code to follow the match';
const _refereeLabel = 'QR code for the referee (VolleyRef)';
const _showButton = 'Show referee QR';
const _download = 'Download QR';
const _print = 'Print QR';
const _token = 'abcDEF123_-xyzABC0987';

void main() {
  setUpAll(loadBundledRoboto);

  group('MatchPage QR actions (S116)', () {
    testWidgets('owner + public: actions are under the spectator QR', (
      tester,
    ) async {
      final files = FakeFileDownloadService();
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        fileDownload: files,
      );

      expect(find.byType(QrActions), findsOneWidget);
      expect(find.text(_download), findsOneWidget);
      expect(find.text(_print), findsOneWidget);
      final codeBottom = tester
          .getRect(find.bySemanticsLabel(_spectatorLabel))
          .bottom;
      expect(
        tester.getTopLeft(find.text(_download)).dy,
        greaterThan(codeBottom),
      );
    });

    testWidgets(
      'the referee QR gets no actions, the spectator QR keeps its one',
      (tester) async {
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
          fileDownload: FakeFileDownloadService(),
        );

        await tester.ensureVisible(find.text(_showButton));
        await tester.tap(find.text(_showButton));
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel(_refereeLabel), findsWidgets);
        expect(find.byType(QrActions), findsOneWidget);
        expect(find.text(_download), findsOneWidget);
        expect(find.text(_print), findsOneWidget);
      },
    );

    testWidgets('owner + private: no actions', (tester) async {
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        detail: matchDetailFixture(isPublic: false),
        fileDownload: FakeFileDownloadService(),
      );

      expect(find.bySemanticsLabel(_spectatorLabel), findsOneWidget);
      expect(find.byType(QrActions), findsNothing);
    });

    testWidgets('owner + public + archived: no actions', (tester) async {
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        detail: matchDetailFixture(isArchived: true),
        fileDownload: FakeFileDownloadService(),
      );

      expect(find.byType(QrActions), findsNothing);
    });

    testWidgets('a signed-in non-owner gets no actions', (tester) async {
      await pumpMatchPage(
        tester,
        signedIn: matchOther,
        siteUrl: matchSiteUrl,
        fileDownload: FakeFileDownloadService(),
      );

      expect(find.byType(QrActions), findsNothing);
      expect(find.text(_download), findsNothing);
    });

    testWidgets('an anonymous visitor gets no actions', (tester) async {
      await pumpMatchPage(
        tester,
        siteUrl: matchSiteUrl,
        fileDownload: FakeFileDownloadService(),
      );

      expect(find.byType(QrActions), findsNothing);
    });

    testWidgets('an empty SITE_URL builds no actions', (tester) async {
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        fileDownload: FakeFileDownloadService(),
      );

      expect(find.byType(QrActions), findsNothing);
    });

    testWidgets('a platform without file downloads builds no actions', (
      tester,
    ) async {
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        fileDownload: FakeFileDownloadService(isSupported: false),
      );

      expect(find.bySemanticsLabel(_spectatorLabel), findsOneWidget);
      expect(find.byType(QrActions), findsOneWidget);
      expect(find.text(_download), findsNothing);
      expect(find.text(_print), findsNothing);
    });
  });
}
