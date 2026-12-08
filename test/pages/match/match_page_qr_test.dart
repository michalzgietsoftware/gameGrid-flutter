import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

MatchDetail _detail({bool isPublic = true}) => MatchDetail(
  match: Match(
    id: _matchId,
    scheduledAt: DateTime.utc(2026, 12, 7, 10, 30),
    status: MatchStatus.scheduled,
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
}) async {
  final matches = FakeMatchService()
    ..detailResult = Ok(_detail(isPublic: isPublic));
  final deps = testAppDependencies(matches: matches);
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
  });
}
