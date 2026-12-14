import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_detail.dart';
import 'package:game_grid/pages/match/match_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_file_download_service.dart';
import '../../fakes/fake_match_live_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

/// Shared by the match page widget tests (S43, S86, S88).
const matchPageId = 'm1';
const matchOwner = AppUser(id: 'owner', email: 'owner@example.com');
const matchOther = AppUser(id: 'other', email: 'other@example.com');
const matchSiteUrl = 'https://gamegrid.example/';

/// A match of league `l1` owned by [matchOwner]. A live match is SCHEDULED with [startedAt] set.
MatchDetail matchDetailFixture({
  bool isPublic = true,
  MatchStatus status = MatchStatus.scheduled,
  DateTime? startedAt,
  MatchStatsStatus statsStatus = MatchStatsStatus.none,
  bool isArchived = false,
}) => MatchDetail(
  match: Match(
    id: matchPageId,
    scheduledAt: DateTime.utc(2026, 12, 7, 10, 30),
    status: status,
    homeTeam: const MatchTeam(id: 't1', name: 'Red Hawks'),
    awayTeam: const MatchTeam(id: 't2', name: 'Blue Foxes'),
    startedAt: startedAt,
    statsStatus: statsStatus,
  ),
  league: LeagueInfo(
    id: 'l1',
    name: 'Summer Cup',
    seasonName: 'Season 2027',
    ownerId: matchOwner.id,
    isPublic: isPublic,
    archivedAt: isArchived ? DateTime.utc(2026, 12, 1) : null,
  ),
);

/// Mounts the match page with [signedIn] as the session user (null = anonymous) and returns the
/// live fake, so a test can preload or inspect it.
Future<FakeMatchLiveService> pumpMatchPage(
  WidgetTester tester, {
  AppUser? signedIn,
  MatchDetail? detail,
  String siteUrl = '',
  FakeMatchLiveService? matchLive,
  FakeMatchService? matches,
  FakeFileDownloadService? fileDownload,
  Locale locale = const Locale('en'),
}) async {
  final fakeMatches = matches ?? FakeMatchService();
  fakeMatches.detailResult = Ok(detail ?? matchDetailFixture());
  final live = matchLive ?? FakeMatchLiveService();
  final deps = testAppDependencies(
    matches: fakeMatches,
    matchLive: live,
    fileDownload: fileDownload,
    siteUrl: siteUrl,
  );
  (deps.auth as FakeAuthService).currentUser = signedIn;
  deps.session.start();
  await pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.matchPath(matchPageId),
    locale: locale,
    routes: [
      GoRoute(
        path: Routes.match,
        builder: (context, state) =>
            MatchPage(matchId: state.pathParameters['matchId']!),
      ),
    ],
  );
  await tester.pumpAndSettle();
  return live;
}
