import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/components/test_id.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/models/my_referee_assignment.dart';
import 'package:game_grid/models/staff_link.dart';
import 'package:game_grid/models/team_profile.dart';
import 'package:game_grid/pages/dashboard/dashboard_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_match_referee_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_team_profile_service.dart';
import '../../fakes/fake_team_roster_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

League _league(String id, LeagueStatus status, {String userId = 'user-1'}) {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: id,
    userId: userId,
    name: 'League $id',
    seasonName: 'Season 2027',
    status: status,
    startDate: DateTime.utc(2027, 3, 1, 18),
    isPublic: false,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

const _lifecycleOn = FeatureFlags.allOn();

FakeLeagueService _fake() => FakeLeagueService(
  leagues: [
    _league('p1', LeagueStatus.planned),
    _league('p2', LeagueStatus.planned),
    _league('s1', LeagueStatus.started),
    _league('f1', LeagueStatus.finished),
    _league('other', LeagueStatus.planned, userId: 'user-2'),
  ],
);

Future<GoRouter> _pump(
  WidgetTester tester, {
  required FakeLeagueService leagues,
  FeatureFlags flags = _lifecycleOn,
  Locale locale = const Locale('en'),
  FakeAccountRoleService? accountRoles,
  FakeTeamProfileService? teams,
  FakeMatchRefereeService? referees,
  FakeTeamRosterService? roster,
}) {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: flags,
    buildInfo: const BuildInfo(version: 'v0.3.0', envName: 'local'),
    leagues: leagues,
    accountRoles: accountRoles,
    teamProfiles: teams,
    matchReferees: referees,
    teamRoster: roster,
  );
  return pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.dashboard,
    locale: locale,
    routes: [
      GoRoute(
        path: Routes.dashboard,
        builder: (context, state) => const DashboardPage(),
      ),
      GoRoute(
        path: Routes.league,
        builder: (context, state) => Scaffold(
          body: Text('league page ${state.pathParameters['leagueId']}'),
        ),
      ),
    ],
  );
}

void main() {
  setUpAll(loadBundledRoboto);

  group('create league needs the organizer role (S138)', () {
    final createButton = find.byWidgetPredicate(
      (w) => w is TestId && w.id == 'create-league-button',
    );

    testWidgets('with the organizer role My leagues has the create action', (
      tester,
    ) async {
      await _pump(
        tester,
        leagues: _fake(),
        accountRoles: FakeAccountRoleService(roles: {AccountRole.organizer}),
      );
      await tester.pumpAndSettle();
      expect(createButton, findsOneWidget);
    });

    testWidgets('without it My leagues has no create action', (tester) async {
      await _pump(
        tester,
        leagues: _fake(),
        accountRoles: FakeAccountRoleService(roles: {AccountRole.teamOwner}),
      );
      await tester.pumpAndSettle();
      expect(createButton, findsNothing);
    });

    testWidgets('without it the empty state has no create action', (
      tester,
    ) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(),
        accountRoles: FakeAccountRoleService(),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppLocalizationsEn().dashboardEmptyCta), findsNothing);
      expect(createButton, findsNothing);
    });

    testWidgets(
      'with the organizer role the empty state offers the create action',
      (tester) async {
        await _pump(
          tester,
          leagues: FakeLeagueService(),
          accountRoles: FakeAccountRoleService(roles: {AccountRole.organizer}),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(AppLocalizationsEn().dashboardEmptyCta),
          findsOneWidget,
        );
      },
    );

    testWidgets('roles that never load keep the create action hidden', (
      tester,
    ) async {
      await _pump(
        tester,
        leagues: _fake(),
        accountRoles: FakeAccountRoleService(roles: {AccountRole.organizer})
          ..error = const Network(),
      );
      await tester.pumpAndSettle();
      expect(createButton, findsNothing);
    });
  });

  group('role sections (S139)', () {
    final createButton = find.byWidgetPredicate(
      (w) => w is TestId && w.id == 'create-league-button',
    );
    final en = AppLocalizationsEn();

    testWidgets('team owner without leagues sees only My teams', (
      tester,
    ) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(),
        teams: FakeTeamProfileService(
          teams: [
            TeamProfile(
              id: 't1',
              name: 'Sharks',
              isPublic: false,
              myRole: TeamManagerRole.owner,
            ),
          ],
        ),
        accountRoles: FakeAccountRoleService(roles: {AccountRole.teamOwner}),
      );
      await tester.pumpAndSettle();

      expect(find.text(en.dashboardSectionTeams), findsOneWidget);
      expect(find.text('Sharks'), findsOneWidget);
      expect(find.text(en.dashboardSectionLeagues), findsNothing);
      expect(find.text(en.dashboardSectionRefereeing), findsNothing);
      expect(find.text(en.dashboardSectionStatistics), findsNothing);
      expect(find.text(en.teamCreate), findsOneWidget);
    });

    testWidgets(
      'league admin without organizer sees My leagues without create',
      (tester) async {
        await _pump(
          tester,
          leagues: _fake(),
          accountRoles: FakeAccountRoleService(),
        );
        await tester.pumpAndSettle();

        expect(find.text(en.dashboardSectionLeagues), findsOneWidget);
        expect(find.text('League p1'), findsOneWidget);
        expect(createButton, findsNothing);
      },
    );

    testWidgets('no role and no data: the no-roles state', (tester) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(),
        accountRoles: FakeAccountRoleService(),
      );
      await tester.pumpAndSettle();

      expect(find.text(en.dashboardNoRolesTitle), findsOneWidget);
      expect(find.text(en.dashboardNoRolesBody), findsOneWidget);
      expect(find.text(en.dashboardSectionTeams), findsNothing);
    });

    testWidgets(
      'referee: the pending assignment is accepted from the dashboard',
      (tester) async {
        final referees = FakeMatchRefereeService()
          ..myRows = [
            MyRefereeAssignment(
              matchId: 'm1',
              leagueName: 'Winter Cup',
              seasonName: 'Season 2027',
              homeTeamName: 'Home',
              awayTeamName: 'Away',
              scheduledAt: DateTime.utc(2027, 3, 1, 18),
              status: RefereeStatus.pending,
            ),
          ];
        await _pump(
          tester,
          leagues: FakeLeagueService(),
          accountRoles: FakeAccountRoleService(roles: {AccountRole.referee}),
          referees: referees,
        );
        await tester.pumpAndSettle();

        expect(find.text(en.dashboardSectionRefereeing), findsOneWidget);
        // The assignment shows in Notifications (first) and in My refereeing: the first Confirm is the
        // notification's, and one answer refreshes both.
        await tester.tap(find.text(en.myRefereeingConfirm).first);
        await tester.pumpAndSettle();

        expect(referees.recorder.countOf('respond'), 1);
        expect(find.text(en.myRefereeingConfirm), findsNothing);
      },
    );

    testWidgets('statistician: Statistics lists the teams', (tester) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(),
        accountRoles: FakeAccountRoleService(roles: {AccountRole.statistician}),
        roster: FakeTeamRosterService()
          ..staffLinks = [
            StaffLink(
              personId: 'p1',
              teamProfileId: 't1',
              teamName: 'Eagles',
              linkedAt: DateTime.utc(2026, 1, 1),
              isActive: true,
            ),
          ],
      );
      await tester.pumpAndSettle();

      expect(find.text(en.dashboardSectionStatistics), findsOneWidget);
      expect(find.text('Eagles'), findsOneWidget);
    });

    testWidgets('all sections at 360 dp: no overflow', (tester) async {
      // Tall enough for the lazy list to build the lower sections too.
      tester.view.physicalSize = const Size(360, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _pump(
        tester,
        leagues: _fake(),
        accountRoles: FakeAccountRoleService(
          roles: {
            AccountRole.organizer,
            AccountRole.teamOwner,
            AccountRole.referee,
            AccountRole.statistician,
          },
        ),
        teams: FakeTeamProfileService(
          teams: [
            TeamProfile(
              id: 't1',
              name: 'A team with a rather long name for the summary',
              isPublic: false,
              myRole: TeamManagerRole.owner,
            ),
          ],
        ),
        referees: FakeMatchRefereeService()
          ..myRows = [
            MyRefereeAssignment(
              matchId: 'm1',
              leagueName: 'A league with a rather long name',
              seasonName: 'Season 2027',
              homeTeamName: 'Home team',
              awayTeamName: 'Away team',
              scheduledAt: DateTime.utc(2027, 3, 1, 18),
              status: RefereeStatus.pending,
            ),
          ],
        roster: FakeTeamRosterService()
          ..staffLinks = [
            StaffLink(
              personId: 'p1',
              teamProfileId: 't1',
              teamName: 'Eagles',
              linkedAt: DateTime.utc(2026, 1, 1),
              isActive: true,
            ),
          ],
        locale: const Locale('pl'),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Moje sędziowanie'), findsOneWidget);
      expect(find.text('Statystyki'), findsOneWidget);
    });
  });

  group('roles read (S138, S139)', () {
    testWidgets(
      'a failed first read shows the error; Retry reads the roles again',
      (tester) async {
        final roles = FakeAccountRoleService(roles: {AccountRole.organizer})
          ..error = const Network();
        await _pump(tester, leagues: _fake(), accountRoles: roles);
        await tester.pumpAndSettle();

        expect(
          find.text('Connection error. Check your internet connection.'),
          findsOneWidget,
        );
        expect(find.text('League p1'), findsNothing);

        roles.error = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.text('League p1'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is TestId && w.id == 'create-league-button',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'a referee without assignments sees My refereeing with the empty text',
      (tester) async {
        await _pump(
          tester,
          leagues: FakeLeagueService(),
          accountRoles: FakeAccountRoleService(roles: {AccountRole.referee}),
          referees: FakeMatchRefereeService(),
        );
        await tester.pumpAndSettle();

        final en = AppLocalizationsEn();
        expect(find.text(en.dashboardSectionRefereeing), findsOneWidget);
        expect(find.text(en.dashboardRefereeingEmpty), findsOneWidget);
        expect(find.text(en.dashboardNoRolesTitle), findsNothing);
      },
    );
  });
}
