import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/auth/login_page.dart';
import 'package:game_grid/pages/auth/register_page.dart';
import 'package:game_grid/pages/auth/reset_password_page.dart';
import 'package:game_grid/pages/auth/update_password_page.dart';
import 'package:game_grid/pages/dashboard/dashboard_page.dart';
import 'package:game_grid/pages/league/league_detail_page.dart';
import 'package:game_grid/pages/not_found_page.dart';
import 'package:game_grid/pages/profile/profile_page.dart';
import 'package:game_grid/pages/public/public_league_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../fakes/fake_league_member_service.dart';
import '../fakes/fake_league_service.dart';
import '../fakes/fake_match_service.dart';
import '../fakes/fake_team_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/pump_router.dart';
import '../helpers/test_dependencies.dart';
import '../pages/match/match_page_harness.dart';

/// Overflow sweep (S51): every screen of the route table at 320 dp with text scale 2.0, in English
/// and Polish (the longer strings). Screens with their own width tests at other sizes keep them;
/// this file is the one place that covers the whole route table at the worst size.
const _phone = Size(320, 640);
const _locales = [Locale('en'), Locale('pl')];

/// The view is 320 dp wide at device pixel ratio 1; text is scaled 2.0 through the platform, as
/// the user setting does (MediaQuery takes it from there).
void _worstCase(WidgetTester tester) {
  tester.view.physicalSize = _phone;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

League _league(String id, LeagueStatus status) {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: id,
    userId: 'user-1',
    name: 'Mistrzostwa Letniej Ligi Siatkówki Amatorskiej',
    seasonName: 'Sezon 2027/2028 jesienny',
    status: status,
    startDate: DateTime.utc(2027, 3, 1, 18),
    isPublic: true,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

/// Members of the league (S123): an owner with a long name and e-mail, an admin and a viewer, so the
/// Members tab lays out its rows with the role badge and the menu button at 320 dp.
FakeLeagueMemberService _membersFor() => FakeLeagueMemberService(
  membersByLeague: {
    'l1': const [
      LeagueMember(
        userId: 'owner',
        role: LeagueRole.owner,
        fullName: 'Bartłomiej Maksymilian Wiśniewski-Kowalczyk',
        email: 'bartlomiej.maksymilian.wisniewski@example.com',
      ),
      LeagueMember(
        userId: 'ann',
        role: LeagueRole.admin,
        fullName: 'Anna Sobczak-Mazurkiewicz',
      ),
      LeagueMember(userId: 'bob', role: LeagueRole.viewer),
    ],
  },
);

/// One scheduled match between the two league teams, so the Schedule tab has rows.
FakeMatchService _matchesFor() => FakeMatchService(
  matches: [
    Match(
      id: 'm1',
      scheduledAt: DateTime.utc(2027, 3, 6, 17),
      status: MatchStatus.scheduled,
      homeTeam: const MatchTeam(id: 't1', name: 'Drużyna Pierwsza'),
      awayTeam: const MatchTeam(id: 't2', name: 'Second Team'),
    ),
  ],
);

/// Flings the page header away (S51) until the pinned tab bar is on screen, then returns its rect.
/// The precondition makes sure the check below cannot pass without the tab bar.
Future<Rect> _scrollHeaderAway(WidgetTester tester) async {
  await tester.fling(
    find.byType(NestedScrollView),
    const Offset(0, -1500),
    3000,
  );
  await tester.pumpAndSettle();
  // The fling can carry the tab body on past its top. Put the body back at its top; the header
  // stays away, so the first content is at rest under the pinned tab bar.
  final body = find.descendant(
    of: find.byType(CustomScrollView),
    matching: find.byType(Scrollable),
  );
  tester.state<ScrollableState>(body.first).position.jumpTo(0);
  await tester.pumpAndSettle();
  expect(find.byType(TabBar), findsOneWidget);
  return tester.getRect(find.byType(TabBar));
}

/// The first content of a tab starts below the pinned tab bar, not under it (S51).
void _expectBelowTabBar(WidgetTester tester, Rect bar, Finder content) {
  expect(tester.takeException(), isNull);
  expect(content, findsOneWidget);
  expect(tester.getRect(content).top, greaterThanOrEqualTo(bar.bottom));
}

/// The tap target of the schedule's first date field. Its floating label sits on the outline, so
/// the label text itself can be higher than the field: the field's box is what must clear the bar.
Finder _dateFieldFrom(AppLocalizations l10n) => find.ancestor(
  of: find.text(l10n.scheduleDateFrom),
  matching: find.byType(InkWell),
);

/// Mounts [page] at [location] (matching [path]) in [locale] at the worst-case view.
Future<void> _pump(
  WidgetTester tester, {
  required String location,
  required String path,
  required Widget Function(GoRouterState state) builder,
  required Locale locale,
  AppDependencies? deps,
}) async {
  _worstCase(tester);
  await pumpTestRouter(
    tester,
    deps: deps ?? testAppDependencies(),
    location: location,
    locale: locale,
    routes: [GoRoute(path: path, builder: (context, state) => builder(state))],
  );
  await tester.pumpAndSettle();
}

/// Each screen is a named case; the loop runs it in both locales.
final _cases =
    <
      ({
        String name,
        String location,
        String path,
        Widget Function(GoRouterState) builder,
        AppDependencies Function()? deps,
      })
    >[
      (
        name: 'login',
        location: Routes.login,
        path: Routes.login,
        builder: (_) => const LoginPage(),
        deps: null,
      ),
      (
        name: 'register',
        location: Routes.register,
        path: Routes.register,
        builder: (_) => const RegisterPage(),
        deps: null,
      ),
      (
        name: 'forgot password',
        location: Routes.resetPassword,
        path: Routes.resetPassword,
        builder: (_) => const ResetPasswordPage(),
        deps: null,
      ),
      (
        name: 'update password',
        location: Routes.updatePassword,
        path: Routes.updatePassword,
        builder: (_) => const UpdatePasswordPage(),
        deps: null,
      ),
      (
        name: 'profile',
        location: Routes.profile,
        path: Routes.profile,
        builder: (_) => const ProfilePage(),
        deps: null,
      ),
      (
        name: '404',
        location: '/missing',
        path: '/missing',
        builder: (_) => const NotFoundPage(),
        deps: null,
      ),
      (
        name: 'dashboard with leagues',
        location: Routes.dashboard,
        path: Routes.dashboard,
        builder: (_) => const DashboardPage(),
        deps: () => testAppDependencies(
          leagues: FakeLeagueService(
            leagues: [
              _league('p1', LeagueStatus.planned),
              _league('s1', LeagueStatus.started),
              _league('f1', LeagueStatus.finished),
            ],
          ),
        ),
      ),
    ];

void main() {
  setUpAll(loadBundledRoboto);

  for (final locale in _locales) {
    final lang = locale.languageCode;

    for (final tc in _cases) {
      testWidgets('$lang: ${tc.name} at 320 dp, text scale 2, no overflow', (
        tester,
      ) async {
        await _pump(
          tester,
          location: tc.location,
          path: tc.path,
          builder: tc.builder,
          locale: locale,
          deps: tc.deps?.call(),
        );
        expect(tester.takeException(), isNull);
      });
    }

    for (final tab in LeagueTab.values) {
      testWidgets('$lang: league ${tab.name} tab at 320 dp, text scale 2', (
        tester,
      ) async {
        await _pump(
          tester,
          location: Routes.leagueTabPath('l1', tab),
          path: Routes.league,
          locale: locale,
          deps: testAppDependencies(
            leagues: FakeLeagueService(
              leagues: [_league('l1', LeagueStatus.started)],
            ),
            leagueMembers: _membersFor(),
            teams: FakeTeamService(
              teams: [
                for (final name in [
                  'Drużyna Pierwsza',
                  'Second Team Long Name',
                ])
                  Team(id: name, leagueId: 'l1', name: name),
              ],
            ),
          ),
          builder: (state) => LeagueDetailPage(
            leagueId: state.pathParameters['leagueId']!,
            tab: LeagueTab.fromQuery(
              state.uri.queryParameters[Routes.leagueTabQuery],
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
      '$lang: league header with the waiting notice at 320 dp, text scale 2',
      (tester) async {
        await _pump(
          tester,
          location: Routes.leagueTabPath('l1', LeagueTab.teams),
          path: Routes.league,
          locale: locale,
          deps: testAppDependencies(
            leagues: FakeLeagueService(
              leagues: [
                League(
                  id: 'l1',
                  userId: 'user-1',
                  name: 'Mistrzostwa Letniej Ligi Siatkówki Amatorskiej',
                  seasonName: 'Sezon 2027/2028 jesienny',
                  status: LeagueStatus.planned,
                  startDate: DateTime.utc(2020, 3, 1, 18),
                  isPublic: false,
                  createdAt: DateTime.utc(2026, 1, 1),
                  updatedAt: DateTime.utc(2026, 1, 1),
                  version: 1,
                ),
              ],
            ),
            teams: FakeTeamService(teams: const []),
            matches: FakeMatchService(matches: const []),
          ),
          builder: (state) => LeagueDetailPage(
            leagueId: state.pathParameters['leagueId']!,
            tab: LeagueTab.fromQuery(
              state.uri.queryParameters[Routes.leagueTabQuery],
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.info_outline), findsOneWidget);
      },
    );

    testWidgets('$lang: public league at 320 dp, text scale 2', (tester) async {
      await _pump(
        tester,
        location: Routes.publicLeaguePath('l1'),
        path: Routes.publicLeague,
        locale: locale,
        deps: testAppDependencies(
          leagues: FakeLeagueService(
            leagues: [_league('l1', LeagueStatus.started)],
          ),
          teams: FakeTeamService(
            teams: [Team(id: 't1', leagueId: 'l1', name: 'Drużyna Pierwsza')],
          ),
          matches: FakeMatchService(
            matches: [
              Match(
                id: 'm1',
                scheduledAt: DateTime.utc(2027, 3, 6, 17),
                status: MatchStatus.scheduled,
                homeTeam: const MatchTeam(id: 't1', name: 'Drużyna Pierwsza'),
                awayTeam: const MatchTeam(id: 't2', name: 'Second Team'),
              ),
            ],
          ),
        ),
        builder: (state) =>
            PublicLeaguePage(leagueId: state.pathParameters['leagueId']!),
      );
      expect(tester.takeException(), isNull);
    });

    for (final tab in LeagueTab.values) {
      testWidgets(
        '$lang: league ${tab.name} tab, header scrolled away at 320 dp, text scale 2',
        (tester) async {
          final l10n = lookupAppLocalizations(locale);
          await _pump(
            tester,
            location: Routes.leagueTabPath('l1', tab),
            path: Routes.league,
            locale: locale,
            deps: testAppDependencies(
              leagues: FakeLeagueService(
                leagues: [_league('l1', LeagueStatus.started)],
              ),
              leagueMembers: _membersFor(),
              teams: FakeTeamService(
                teams: [
                  for (final name in ['Drużyna Pierwsza', 'Second Team'])
                    Team(id: name, leagueId: 'l1', name: name),
                ],
              ),
              matches: _matchesFor(),
            ),
            builder: (state) => LeagueDetailPage(
              leagueId: state.pathParameters['leagueId']!,
              tab: LeagueTab.fromQuery(
                state.uri.queryParameters[Routes.leagueTabQuery],
              ),
            ),
          );
          final bar = await _scrollHeaderAway(tester);
          _expectBelowTabBar(tester, bar, switch (tab) {
            LeagueTab.teams => find.text(l10n.teamsAdd),
            LeagueTab.schedule => _dateFieldFrom(l10n),
            LeagueTab.standings => find.text(l10n.standingsTeam),
            LeagueTab.members => find.text(l10n.membersAdd),
          });
        },
      );
    }

    testWidgets(
      '$lang: public league, header scrolled away at 320 dp, text scale 2',
      (tester) async {
        final l10n = lookupAppLocalizations(locale);
        await _pump(
          tester,
          location: Routes.publicLeaguePath('l1'),
          path: Routes.publicLeague,
          locale: locale,
          deps: testAppDependencies(
            leagues: FakeLeagueService(
              leagues: [_league('l1', LeagueStatus.started)],
            ),
            teams: FakeTeamService(
              teams: [Team(id: 't1', leagueId: 'l1', name: 'Drużyna Pierwsza')],
            ),
            matches: _matchesFor(),
          ),
          builder: (state) =>
              PublicLeaguePage(leagueId: state.pathParameters['leagueId']!),
        );
        var bar = await _scrollHeaderAway(tester);
        _expectBelowTabBar(tester, bar, find.text(l10n.standingsTeam));
        await tester.tap(find.text(l10n.leagueTabSchedule));
        await tester.pumpAndSettle();
        bar = tester.getRect(find.byType(TabBar));
        _expectBelowTabBar(tester, bar, _dateFieldFrom(l10n));
      },
    );

    testWidgets('$lang: match page at 320 dp, text scale 2', (tester) async {
      _worstCase(tester);
      await pumpMatchPage(
        tester,
        signedIn: matchOwner,
        siteUrl: matchSiteUrl,
        locale: locale,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
