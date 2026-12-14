import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/copy_link_button.dart';
import 'package:game_grid/components/match_qr_code.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/pages/league/league_detail_page.dart';
import 'package:game_grid/pages/league/league_header.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_file_download_service.dart';
import '../../fakes/fake_league_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

/// S116 and S118 on the owner's league page: one share row (Copy link, Display QR, and on web Download
/// QR and Print QR); the QR code itself opens in the Display QR dialog. The private hint only for a
/// private league; nothing for an archived league, an empty SITE_URL or another user's league.
const _siteUrl = 'https://gamegrid.example/';
const _leagueId = 'l1';
const _publicUrl = 'https://gamegrid.example/public/leagues/l1';
const _hint = 'This league is private. Make it public to share a link.';
const _qrLabel = 'QR code of the league page';
const _caption = 'Follow the league';
const _pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];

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

/// Lets the real PNG rendering (dart:ui) finish, then rebuilds the tree.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

Finder _inDialog(Finder finder) =>
    find.descendant(of: find.byType(Dialog), matching: finder);

Future<void> _openDialog(WidgetTester tester) async {
  if (tester.getTopLeft(find.text('Display QR')).dy > 600) {
    await tester.drag(find.byType(NestedScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text('Display QR'));
  await tester.pumpAndSettle();
}

void _setNarrow(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  setUpAll(loadBundledRoboto);

  group('league page share row (S116, S118)', () {
    testWidgets('owner + public on web: one row of four actions, no code', (
      tester,
    ) async {
      await _pumpLeaguePage(
        tester,
        league: _league(),
        files: FakeFileDownloadService(),
      );

      expect(find.byType(MatchQrCode), findsNothing);
      expect(find.bySemanticsLabel(_qrLabel), findsNothing);
      expect(find.byType(CopyLinkButton), findsOneWidget);
      expect(find.text(_caption), findsNothing);
      expect(find.text(_hint), findsNothing);

      final top = tester.getTopLeft(find.text('Copy link')).dy;
      for (final label in const ['Display QR', 'Download QR', 'Print QR']) {
        expect(find.text(label), findsOneWidget);
        expect(tester.getTopLeft(find.text(label)).dy, top);
      }
    });

    testWidgets('owner + public: at least 16 dp between the row and the tabs', (
      tester,
    ) async {
      await _pumpLeaguePage(tester, league: _league());

      final row = find.descendant(
        of: find.byType(LeagueHeader),
        matching: find.byType(Wrap),
      );
      expect(row, findsOneWidget);
      final rowBottom = tester.getBottomLeft(row).dy;
      final tabsTop = tester.getTopLeft(find.byType(TabBar)).dy;
      expect(tabsTop - rowBottom, greaterThanOrEqualTo(16));
    });

    testWidgets('owner + public on mobile: Copy link and Display QR only', (
      tester,
    ) async {
      await _pumpLeaguePage(
        tester,
        league: _league(),
        files: FakeFileDownloadService(isSupported: false),
      );

      expect(find.byType(CopyLinkButton), findsOneWidget);
      expect(find.text('Display QR'), findsOneWidget);
      expect(find.text('Download QR'), findsNothing);
      expect(find.text('Print QR'), findsNothing);
    });

    testWidgets('Display QR opens the dialog with the public URL', (
      tester,
    ) async {
      await _pumpLeaguePage(
        tester,
        league: _league(),
        files: FakeFileDownloadService(),
      );

      await _openDialog(tester);

      final code = tester.widget<MatchQrCode>(find.byType(MatchQrCode));
      expect(code.data, _publicUrl);
      expect(find.bySemanticsLabel(_qrLabel), findsWidgets);
      expect(find.text(_caption), findsOneWidget);
      expect(_inDialog(find.text('Download QR')), findsOneWidget);
      expect(_inDialog(find.text('Print QR')), findsOneWidget);

      await tester.tap(_inDialog(find.text('Close')));
      await tester.pumpAndSettle();

      expect(find.byType(MatchQrCode), findsNothing);
    });

    testWidgets('row Download and Print call the service like the dialog', (
      tester,
    ) async {
      final files = FakeFileDownloadService();
      await _pumpLeaguePage(tester, league: _league(), files: files);

      await tester.tap(find.text('Download QR'));
      await _settle(tester);
      expect(files.saves, hasLength(1));
      expect(files.saves.single.fileName, 'gamegrid-summer-cup-qr.png');
      expect(files.saves.single.mimeType, 'image/png');
      expect(files.saves.single.bytes.sublist(0, 8), _pngSignature);

      await tester.tap(find.text('Print QR'));
      await _settle(tester);
      expect(files.prints, hasLength(1));
      expect(files.prints.single.url, _publicUrl);
      expect(files.prints.single.title, 'Summer Cup');

      await _openDialog(tester);
      await tester.tap(_inDialog(find.text('Download QR')));
      await _settle(tester);
      expect(files.saves, hasLength(2));
      expect(files.saves.last.fileName, files.saves.first.fileName);

      await tester.tap(_inDialog(find.text('Print QR')));
      await _settle(tester);
      expect(files.prints, hasLength(2));
      expect(files.prints.last.url, files.prints.first.url);
      expect(files.prints.last.title, files.prints.first.title);
    });

    testWidgets('owner + public at 320 dp, text scale 2: no overflow', (
      tester,
    ) async {
      _setNarrow(tester);
      await _pumpLeaguePage(
        tester,
        league: _league(),
        files: FakeFileDownloadService(),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Display QR'), findsOneWidget);
      expect(find.text('Download QR'), findsOneWidget);
      expect(find.text('Print QR'), findsOneWidget);

      await _openDialog(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(MatchQrCode), findsOneWidget);
    });

    testWidgets('owner + private: the hint only, no row and no code', (
      tester,
    ) async {
      await _pumpLeaguePage(
        tester,
        league: _league(isPublic: false),
        files: FakeFileDownloadService(),
      );

      expect(find.text(_hint), findsOneWidget);
      expect(find.byType(MatchQrCode), findsNothing);
      expect(find.text('Display QR'), findsNothing);
      expect(find.text('Download QR'), findsNothing);
    });

    testWidgets('owner + public + archived: nothing', (tester) async {
      await _pumpLeaguePage(
        tester,
        league: _league(archived: true),
        files: FakeFileDownloadService(),
      );

      expect(find.byType(MatchQrCode), findsNothing);
      expect(find.text('Display QR'), findsNothing);
      expect(find.text(_hint), findsNothing);
    });

    testWidgets('an empty SITE_URL builds no row', (tester) async {
      await _pumpLeaguePage(
        tester,
        league: _league(),
        siteUrl: '',
        files: FakeFileDownloadService(),
      );

      expect(find.byType(MatchQrCode), findsNothing);
      expect(find.text('Display QR'), findsNothing);
      expect(find.text('Download QR'), findsNothing);
    });
  });
}
