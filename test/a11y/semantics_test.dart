import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/bracket/bracket_node_view.dart';
import 'package:game_grid/components/bracket/bracket_view.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/tournament/bracket.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/league_invitation.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/pages/auth/login_page.dart';
import 'package:game_grid/pages/dashboard/dashboard_page.dart';
import 'package:game_grid/pages/league/add_result_dialog.dart';
import 'package:game_grid/pages/league/league_detail_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../fakes/fake_invitation_service.dart';
import '../fakes/fake_league_service.dart';
import '../fakes/fake_match_service.dart';
import '../fakes/fake_preferences_service.dart';
import '../fakes/fake_team_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/pump_app.dart';
import '../helpers/pump_router.dart';
import '../helpers/test_dependencies.dart';
import '../pages/match/match_page_harness.dart';

/// Semantics guideline checks (S51): tap targets of at least 48 dp, labelled tappable widgets and
/// text contrast. Covers login, dashboard, the league tabs, the set-by-set result dialog and the
/// match page (owner and public). Each screen is a separate test so a failure names the screen.
const _phone = Size(360, 740);
const _privateHint = 'This league is private. Make it public to share a link.';

void _phoneView(WidgetTester tester) {
  tester.view.physicalSize = _phone;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The three guidelines every screen in this file must meet.
Future<void> _expectGuidelines(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

League _league(String id, LeagueStatus status, {bool isPublic = false}) {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: id,
    userId: 'user-1',
    name: 'League $id',
    seasonName: 'Season 2027',
    status: status,
    startDate: DateTime.utc(2027, 3, 1, 18),
    isPublic: isPublic,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

Match _scheduledMatch() => Match(
  id: 'm-1',
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: MatchStatus.scheduled,
  homeTeam: const MatchTeam(id: 'a', name: 'Alpha'),
  awayTeam: const MatchTeam(id: 'b', name: 'Bravo'),
);

/// A bracket of 8: round 1 finished, live, scheduled and walkover, later rounds placeholders.
List<BracketNodeView> _bracketOf8() {
  BracketSideView team(
    String name,
    String source, {
    int? sets,
    bool win = false,
  }) => BracketSideView(
    source: source,
    teamName: name,
    sets: sets,
    isWinner: win,
  );
  BracketSideView slot(String source) => BracketSideView(source: source);
  BracketNodeView round1(int p, BracketNodeState state) => BracketNodeView(
    round: 1,
    position: p,
    home: team(
      'Team ${2 * p - 1}',
      'seed:${2 * p - 1}',
      sets: state == BracketNodeState.finished ? 3 : null,
      win: state == BracketNodeState.finished,
    ),
    away: team(
      'Team ${2 * p}',
      'seed:${2 * p}',
      sets: state == BracketNodeState.finished ? 1 : null,
    ),
    state: state,
    matchId: 'm-$p',
    scheduledAt: DateTime(2027, 6, 5, 9 + p, 30),
    court: '$p',
  );
  return [
    round1(1, BracketNodeState.finished),
    round1(2, BracketNodeState.live),
    round1(3, BracketNodeState.scheduled),
    round1(4, BracketNodeState.walkover),
    for (var p = 1; p <= 2; p++)
      BracketNodeView(
        round: 2,
        position: p,
        home: slot('winner:1:${2 * p - 1}'),
        away: slot('winner:1:${2 * p}'),
        state: BracketNodeState.placeholder,
      ),
    BracketNodeView(
      round: 3,
      position: 1,
      home: slot('winner:2:1'),
      away: slot('winner:2:2'),
      state: BracketNodeState.placeholder,
    ),
    BracketNodeView(
      round: 3,
      position: 1,
      kind: NodeKind.thirdPlace,
      home: slot('loser:2:1'),
      away: slot('loser:2:2'),
      state: BracketNodeState.placeholder,
    ),
  ];
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('bracket of 8 meets the guidelines', (tester) async {
    _phoneView(tester);
    await pumpApp(
      tester,
      Scaffold(
        body: BracketView(size: 8, nodes: _bracketOf8(), onOpenMatch: (_) {}),
      ),
      deps: testAppDependencies(),
    );
    await tester.pumpAndSettle();

    await _expectGuidelines(tester);
  });

  testWidgets('login meets the guidelines', (tester) async {
    _phoneView(tester);
    await pumpApp(tester, const LoginPage(), deps: testAppDependencies());
    await tester.pumpAndSettle();

    await _expectGuidelines(tester);
  });

  testWidgets('dashboard with leagues meets the guidelines', (tester) async {
    _phoneView(tester);
    final deps = fakeDependencies(
      preferences: FakePreferencesService(),
      flags: const FeatureFlags.allOn(),
      buildInfo: const BuildInfo(version: 'v0.7.0', envName: 'local'),
      leagues: FakeLeagueService(
        leagues: [
          _league('p1', LeagueStatus.planned),
          _league('s1', LeagueStatus.started),
          _league('f1', LeagueStatus.finished),
        ],
      ),
    );
    await pumpTestRouter(
      tester,
      deps: deps,
      location: Routes.dashboard,
      routes: [
        GoRoute(
          path: Routes.dashboard,
          builder: (context, state) => const DashboardPage(),
        ),
      ],
    );
    await tester.pumpAndSettle();

    await _expectGuidelines(tester);
  });

  // The league fixture is PUBLIC: that is the state with the copy-link button. The private state has
  // its own test below. The private-league hint is taller, which moves the centred teams-tab empty
  // state into the decorative swoosh of AppBackdrop. textContrastGuideline then samples the backdrop
  // colours instead of the glyphs (a false positive; real contrast is about 8:1, see S115 Backtrack),
  // so the public fixture keeps this test on the text it is meant to check.
  for (final tab in LeagueTab.values) {
    testWidgets('league page, ${tab.name} tab meets the guidelines', (
      tester,
    ) async {
      // Taller surface (as the private-state case below): the start date line (S132) and the tab
      // content stay clear of the bottom-right swoosh of AppBackdrop, which the checker misreads.
      tester.view.physicalSize = const Size(360, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final deps = testAppDependencies(
        leagues: FakeLeagueService(
          leagues: [_league('l1', LeagueStatus.planned, isPublic: true)],
        ),
        // The tab gap (S131) moves the empty-state text of the teams and members tabs onto the
        // swoosh, so those tabs get one row each (a team, a pending invitation), not the empty text.
        teams: tab == LeagueTab.teams
            ? FakeTeamService(
                teams: const [Team(id: 't-1', leagueId: 'l1', name: 'Bears')],
              )
            : null,
        leagueInvitations: tab == LeagueTab.members
            ? FakeInvitationService(
                invitations: [
                  LeagueInvitation(
                    id: 'inv-1',
                    email: 'pending@example.com',
                    role: LeagueRole.viewer,
                    createdAt: DateTime.utc(2026, 12, 1),
                    expiresAt: DateTime.utc(2030, 1, 1),
                  ),
                ],
              )
            : null,
      );
      await pumpTestRouter(
        tester,
        deps: deps,
        location: Routes.leagueTabPath('l1', tab),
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

      await _expectGuidelines(tester);
    });
  }

  testWidgets('league page, private hint meets the guidelines', (tester) async {
    // Taller surface so the private-state empty state stays clear of the backdrop swoosh.
    tester.view.physicalSize = const Size(360, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final deps = testAppDependencies(
      leagues: FakeLeagueService(
        leagues: [_league('l1', LeagueStatus.planned)],
      ),
    );
    await pumpTestRouter(
      tester,
      deps: deps,
      location: Routes.leagueTabPath('l1', LeagueTab.teams),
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

    expect(find.text(_privateHint), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  });

  testWidgets('set-by-set result dialog meets the guidelines', (tester) async {
    _phoneView(tester);
    final matches = FakeMatchService(matches: [_scheduledMatch()]);
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showAddResultDialog(
                context,
                matches: matches,
                leagueId: 'league-1',
                match: _scheduledMatch(),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      deps: testAppDependencies(matches: matches),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // Sets are the default entry for a match without a score: the set rows are on screen.
    expect(find.text('Set 1'), findsOneWidget);

    await _expectGuidelines(tester);
  });

  testWidgets('match page, owner, meets the guidelines', (tester) async {
    _phoneView(tester);
    await pumpMatchPage(tester, signedIn: matchOwner, siteUrl: matchSiteUrl);

    await _expectGuidelines(tester);
  });

  testWidgets('match page, public visitor, meets the guidelines', (
    tester,
  ) async {
    _phoneView(tester);
    await pumpMatchPage(tester, siteUrl: matchSiteUrl);

    await _expectGuidelines(tester);
  });
}
