import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/copy_link_button.dart';
import 'package:game_grid/components/match_qr_code.dart';
import 'package:game_grid/components/qr_actions.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/pages/league/league_detail_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_file_download_service.dart';
import '../../fakes/fake_league_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

/// S116 on the owner's league page: the league QR code (payload = the public league URL) with the
/// download and print actions for a public league; the private hint only for a private one; nothing
/// for an archived league, an empty SITE_URL or a platform without file downloads.
const _siteUrl = 'https://gamegrid.example/';
const _leagueId = 'l1';
const _publicUrl = 'https://gamegrid.example/public/leagues/l1';
const _hint = 'This league is private. Make it public to share a link.';
const _qrLabel = 'QR code of the league page';
const _caption = 'Follow the league';

League _league({bool isPublic = true, bool archived = false}) {
  final created = DateTime.utc(2026, 1, 1, 12);
  return League(
    id: _leagueId,
    userId: 'user-1',
    name: 'Summer Cup',
    seasonName: 'Season 2027',
    status: LeagueStatus.planned,
    startDate: DateTime.utc(2027, 3, 1, 12),
    isPublic: isPublic,
    createdAt: created,
    updatedAt: created,
    version: 1,
    archivedAt: archived ? DateTime.utc(2026, 6, 1, 12) : null,
  );
}

Future<void> _pumpLeaguePage(
  WidgetTester tester, {
  required League league,
  String siteUrl = _siteUrl,
  FakeFileDownloadService? files,
}) async {
  final deps = testAppDependencies(
    leagues: FakeLeagueService(leagues: [league]),
    siteUrl: siteUrl,
    fileDownload: files,
  );
  await pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.leaguePath(_leagueId),
    routes: [
      GoRoute(
        path: Routes.league,
        builder: (context, state) => LeagueDetailPage(
          leagueId: state.pathParameters['leagueId']!,
          tab: LeagueTab.fromQuery(
            state.uri.queryParameters[Routes.leagueTabQuery],
          ),
        ),
      ),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledRoboto);

  group('league page QR code (S116)', () {
    testWidgets('owner + public: QR code with the public URL and the actions', (
      tester,
    ) async {
      await _pumpLeaguePage(
        tester,
        league: _league(),
        files: FakeFileDownloadService(),
      );

      final codes = tester.widgetList<MatchQrCode>(find.byType(MatchQrCode));
      expect(codes.map((c) => c.data), [_publicUrl]);
      expect(find.bySemanticsLabel(_qrLabel), findsOneWidget);
      expect(find.text(_caption), findsOneWidget);
      expect(find.byType(QrActions), findsOneWidget);
      expect(find.text('Download PNG'), findsOneWidget);
      expect(find.text('Print'), findsOneWidget);
      expect(find.byType(CopyLinkButton), findsOneWidget);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('owner + public at 320 dp, text scale 2: no overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await _pumpLeaguePage(
        tester,
        league: _league(),
        files: FakeFileDownloadService(),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(QrActions), findsOneWidget);
      expect(find.text('Download PNG'), findsOneWidget);
      expect(find.text('Print'), findsOneWidget);
    });

    testWidgets('owner + private: the hint only, no QR code and no actions', (
      tester,
    ) async {
      await _pumpLeaguePage(
        tester,
        league: _league(isPublic: false),
        files: FakeFileDownloadService(),
      );

      expect(find.text(_hint), findsOneWidget);
      expect(find.byType(MatchQrCode), findsNothing);
      expect(find.byType(QrActions), findsNothing);
    });

    testWidgets('owner + public + archived: nothing', (tester) async {
      await _pumpLeaguePage(
        tester,
        league: _league(archived: true),
        files: FakeFileDownloadService(),
      );

      expect(find.byType(MatchQrCode), findsNothing);
      expect(find.byType(QrActions), findsNothing);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('an empty SITE_URL builds no QR code and no actions', (
      tester,
    ) async {
      await _pumpLeaguePage(
        tester,
        league: _league(),
        siteUrl: '',
        files: FakeFileDownloadService(),
      );

      expect(find.byType(MatchQrCode), findsNothing);
      expect(find.byType(QrActions), findsNothing);
    });

    testWidgets(
      'a platform without file downloads keeps the QR code, no actions',
      (tester) async {
        await _pumpLeaguePage(
          tester,
          league: _league(),
          files: FakeFileDownloadService(isSupported: false),
        );

        expect(find.bySemanticsLabel(_qrLabel), findsOneWidget);
        expect(find.byType(QrActions), findsOneWidget);
        expect(find.text('Download PNG'), findsNothing);
        expect(find.text('Print'), findsNothing);
      },
    );
  });
}
