import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/match_detail.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/pages/auth/login_page.dart';
import 'package:game_grid/pages/match/match_page.dart';
import 'package:game_grid/pages/not_found_page.dart';
import 'package:game_grid/pages/public/public_league_page.dart';
import 'package:game_grid/pages/splash_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:game_grid/services/app_config.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_league_service.dart';
import '../fakes/fake_match_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/test_dependencies.dart';

/// Public access (S43, S45, item 2 of the owner feedback): with the real route table and the real
/// auth guard, a read-only visitor opens the public match and league pages without a login
/// redirect, whatever the session status, and the league link on the match page leads to the
/// public league page.
const _config = AppConfig(
  supabaseUrl: 'http://127.0.0.1:54321',
  supabaseAnonKey: 'k',
  siteUrl: 'http://localhost:8080',
  envName: 'local',
);

const _matchId = 'm1';
const _leagueId = 'l1';

final _league = League(
  id: _leagueId,
  userId: 'owner',
  name: 'Summer Cup',
  seasonName: 'Season 2027',
  status: LeagueStatus.started,
  startDate: DateTime.utc(2027, 3, 1, 12),
  isPublic: true,
  createdAt: DateTime.utc(2026, 1, 1, 12),
  updatedAt: DateTime.utc(2026, 1, 1, 12),
  version: 1,
);

final _detail = MatchDetail(
  match: Match(
    id: _matchId,
    scheduledAt: DateTime.utc(2027, 3, 6, 17),
    status: MatchStatus.scheduled,
    homeTeam: const MatchTeam(id: 't0', name: 'Red Hawks'),
    awayTeam: const MatchTeam(id: 't1', name: 'Blue Foxes'),
  ),
  league: const LeagueInfo(
    id: _leagueId,
    name: 'Summer Cup',
    seasonName: 'Season 2027',
    ownerId: 'owner',
    isPublic: true,
  ),
);

/// Mounts the whole app at [location]. [signedOut] starts the session as a visitor; otherwise the
/// session status stays unknown (no initial session event yet).
Future<void> _mount(
  WidgetTester tester,
  String location, {
  required bool signedOut,
}) async {
  final deps = testAppDependencies(
    leagues: FakeLeagueService(leagues: [_league]),
    matches: FakeMatchService()..detailResult = Ok(_detail),
  );
  if (signedOut) {
    (deps.auth as FakeAuthService).currentUser = null;
    deps.session.start();
  }
  tester.binding.platformDispatcher.defaultRouteNameTestValue = location;
  addTearDown(
    () => tester.binding.platformDispatcher.defaultRouteNameTestValue = '/',
  );
  await tester.pumpWidget(
    Dependencies(
      dependencies: deps,
      child: GameGridApp(
        config: _config,
        session: deps.session,
        flags: deps.flags,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Pages the visitor must never be sent to from a public route.
void _expectNoLoginOrSplash() {
  expect(find.byType(LoginPage), findsNothing);
  expect(find.byType(SplashPage), findsNothing);
}

void main() {
  setUpAll(loadBundledRoboto);

  for (final signedOut in [true, false]) {
    final status = signedOut ? 'signed out' : 'unknown';

    group('public pages with a $status session', () {
      testWidgets('/matches/$_matchId renders the match page, no redirect', (
        tester,
      ) async {
        await _mount(tester, Routes.matchPath(_matchId), signedOut: signedOut);

        expect(find.byType(MatchPage), findsOneWidget);
        expect(find.byType(NotFoundPage), findsNothing);
        _expectNoLoginOrSplash();
      });

      testWidgets(
        '/public/leagues/$_leagueId renders the public league page, no redirect',
        (tester) async {
          await _mount(
            tester,
            Routes.publicLeaguePath(_leagueId),
            signedOut: signedOut,
          );

          expect(find.byType(PublicLeaguePage), findsOneWidget);
          expect(find.byType(NotFoundPage), findsNothing);
          _expectNoLoginOrSplash();
        },
      );

      testWidgets(
        'the league link on the match page opens the public league page',
        (tester) async {
          await _mount(
            tester,
            Routes.matchPath(_matchId),
            signedOut: signedOut,
          );
          expect(find.byType(MatchPage), findsOneWidget);

          await tester.tap(find.text('Summer Cup - Season 2027'));
          await tester.pumpAndSettle();

          expect(find.byType(PublicLeaguePage), findsOneWidget);
          expect(find.byType(NotFoundPage), findsNothing);
          _expectNoLoginOrSplash();
        },
      );
    });
  }
}
