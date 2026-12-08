import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/match_qr_code.dart';
import 'package:game_grid/domain/match_qr_payload.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_detail.dart';
import 'package:game_grid/pages/match/match_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

const _matchId = 'm1';
const _owner = AppUser(id: 'owner', email: 'owner@example.com');
const _other = AppUser(id: 'other', email: 'other@example.com');
const _qrLabel = 'QR code for the referee app';
const _spectatorLabel = 'QR code to follow the match';
const _siteUrl = 'https://gamegrid.example/';
const _spectatorUrl = 'https://gamegrid.example/matches/m1';

MatchDetail _detail({
  bool isPublic = true,
  MatchStatus status = MatchStatus.scheduled,
}) => MatchDetail(
  match: Match(
    id: _matchId,
    scheduledAt: DateTime.utc(2026, 12, 7, 10, 30),
    status: status,
    homeTeam: const MatchTeam(id: 't1', name: 'Red Hawks'),
    awayTeam: const MatchTeam(id: 't2', name: 'Blue Foxes'),
  ),
  league: LeagueInfo(
    id: 'l1',
    name: 'Summer Cup',
    seasonName: 'Season 2027',
    ownerId: _owner.id,
    isPublic: isPublic,
  ),
);

/// Mounts the match page with [signedIn] as the session user (null = anonymous).
Future<void> _pump(
  WidgetTester tester, {
  AppUser? signedIn,
  bool isPublic = true,
  MatchStatus status = MatchStatus.scheduled,
  String siteUrl = '',
}) async {
  final matches = FakeMatchService()
    ..detailResult = Ok(_detail(isPublic: isPublic, status: status));
  final deps = testAppDependencies(matches: matches, siteUrl: siteUrl);
  (deps.auth as FakeAuthService).currentUser = signedIn;
  deps.session.start();
  await pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.matchPath(_matchId),
    routes: [
      GoRoute(
        path: Routes.match,
        builder: (context, state) =>
            MatchPage(matchId: state.pathParameters['matchId']!),
      ),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledRoboto);

  group('MatchPage QR code', () {
    testWidgets('the league owner sees the QR code with its label', (
      tester,
    ) async {
      await _pump(tester, signedIn: _owner);

      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.bySemanticsLabel(_qrLabel), findsOneWidget);
    });

    testWidgets('a signed-in non-owner does not get the QR code in the tree', (
      tester,
    ) async {
      await _pump(tester, signedIn: _other);

      expect(find.byType(QrImageView), findsNothing);
      expect(find.bySemanticsLabel(_qrLabel), findsNothing);
    });

    testWidgets('an anonymous visitor does not get the QR code in the tree', (
      tester,
    ) async {
      await _pump(tester);

      expect(find.byType(QrImageView), findsNothing);
      expect(find.bySemanticsLabel(_qrLabel), findsNothing);
    });

    testWidgets('the owner QR lays out at 320 dp and text scale 2', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await _pump(tester, signedIn: _owner);

      expect(tester.takeException(), isNull);
      expect(find.byType(QrImageView), findsOneWidget);
    });

    testWidgets(
      'the owner sees both codes for a SCHEDULED match, spectator first',
      (tester) async {
        await _pump(tester, signedIn: _owner, siteUrl: _siteUrl);

        expect(find.byType(QrImageView), findsNWidgets(2));
        expect(find.bySemanticsLabel(_spectatorLabel), findsOneWidget);
        expect(find.bySemanticsLabel(_qrLabel), findsOneWidget);
        final codes = tester.widgetList<MatchQrCode>(find.byType(MatchQrCode));
        expect(codes.map((c) => c.data), [
          _spectatorUrl,
          matchQrPayload(_detail()),
        ]);
        expect(find.text('Follow the score'), findsOneWidget);
        expect(find.text('For the referee'), findsOneWidget);
      },
    );

    testWidgets(
      'a FINISHED match keeps the spectator code and drops the referee code',
      (tester) async {
        await _pump(
          tester,
          signedIn: _owner,
          status: MatchStatus.finished,
          siteUrl: _siteUrl,
        );

        expect(find.byType(QrImageView), findsOneWidget);
        expect(find.bySemanticsLabel(_spectatorLabel), findsOneWidget);
        expect(find.bySemanticsLabel(_qrLabel), findsNothing);
        final code = tester.widget<MatchQrCode>(find.byType(MatchQrCode));
        expect(code.data, _spectatorUrl);
      },
    );

    testWidgets('a FINISHED match with no SITE_URL shows no QR code at all', (
      tester,
    ) async {
      await _pump(tester, signedIn: _owner, status: MatchStatus.finished);

      expect(find.byType(QrImageView), findsNothing);
    });

    testWidgets(
      'an empty SITE_URL builds no spectator code, the referee code stays',
      (tester) async {
        await _pump(tester, signedIn: _owner);

        expect(find.bySemanticsLabel(_spectatorLabel), findsNothing);
        expect(find.bySemanticsLabel(_qrLabel), findsOneWidget);
      },
    );

    testWidgets(
      'a non-owner never gets the spectator code, even with a SITE_URL',
      (tester) async {
        await _pump(tester, signedIn: _other, siteUrl: _siteUrl);

        expect(find.bySemanticsLabel(_spectatorLabel), findsNothing);
        expect(find.byType(QrImageView), findsNothing);
      },
    );

    testWidgets('an anonymous visitor never gets the spectator code', (
      tester,
    ) async {
      await _pump(tester, siteUrl: _siteUrl);

      expect(find.bySemanticsLabel(_spectatorLabel), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
    });

    testWidgets(
      'both codes lay out at 320 dp and text scale 2 without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await _pump(tester, signedIn: _owner, siteUrl: _siteUrl);

        expect(tester.takeException(), isNull);
        expect(find.byType(QrImageView), findsNWidgets(2));
      },
    );
  });
}
