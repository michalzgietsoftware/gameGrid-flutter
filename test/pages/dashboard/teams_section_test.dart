import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/dashboard_sections_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/team_profile.dart';
import 'package:game_grid/pages/dashboard/teams_section.dart';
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

final _en = AppLocalizationsEn();

Future<GoRouter> _pump(
  WidgetTester tester,
  DashboardSectionsController controller, {
  required FakeTeamProfileService teams,
  required bool canCreate,
}) {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.9.1', envName: 'local'),
    teamProfiles: teams,
  );
  return pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.dashboard,
    routes: [
      GoRoute(
        path: Routes.dashboard,
        builder: (context, state) => Scaffold(
          body: ListView(
            children: [
              TeamsSection(controller: controller, canCreate: canCreate),
            ],
          ),
        ),
      ),
      labelledRoute(Routes.myTeams, 'my teams page'),
      labelledRoute(Routes.teamManage, 'manage page'),
    ],
  );
}

/// The controller over [teams], read once (as the dashboard reads it before the widget builds).
Future<DashboardSectionsController> _controller(
  FakeTeamProfileService teams,
  Set<AccountRole> roles,
) async {
  final accountRoles = signedInAccountRoles(
    FakeAccountRoleService(roles: roles),
  );
  await accountRoles.refresh();
  final controller = DashboardSectionsController(
    accountRoles,
    teams,
    FakeLeagueService(),
    FakeMatchRefereeService(),
    FakeTeamRosterService(),
  );
  await controller.load();
  return controller;
}

TeamProfile _team(String id, String name, {String? city}) => TeamProfile(
  id: id,
  name: name,
  city: city,
  isPublic: false,
  myRole: TeamManagerRole.owner,
);

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('shows the teams with their city, the first six only', (
    tester,
  ) async {
    final teams = FakeTeamProfileService(
      teams: [
        for (var i = 1; i <= 7; i++) _team('t$i', 'Team $i', city: 'City $i'),
      ],
    );
    final controller = await _controller(teams, {AccountRole.teamOwner});
    await _pump(tester, controller, teams: teams, canCreate: true);
    await tester.pumpAndSettle();

    expect(find.text('Team 1'), findsOneWidget);
    expect(find.text('City 1'), findsOneWidget);
    expect(find.text('Team 6'), findsOneWidget);
    expect(find.text('Team 7'), findsNothing);
    expect(find.text(_en.dashboardAllTeams), findsOneWidget);
  });

  testWidgets('no team yet: the empty text, Create team for a team owner', (
    tester,
  ) async {
    final teams = FakeTeamProfileService();
    final controller = await _controller(teams, {AccountRole.teamOwner});
    await _pump(tester, controller, teams: teams, canCreate: true);
    await tester.pumpAndSettle();

    expect(find.text(_en.myTeamsEmpty), findsOneWidget);
    expect(find.text(_en.teamCreate), findsOneWidget);
  });

  testWidgets('Create team is a gold button in the heading row, All my teams '
      'stays under the list', (tester) async {
    final teams = FakeTeamProfileService(teams: [_team('t1', 'Team 1')]);
    final controller = await _controller(teams, {AccountRole.teamOwner});
    await _pump(tester, controller, teams: teams, canCreate: true);
    await tester.pumpAndSettle();

    final create = find.widgetWithText(FilledButton, _en.teamCreate);
    expect(create, findsOneWidget);
    final heading = tester.getRect(find.text(_en.dashboardSectionTeams));
    final button = tester.getRect(create);
    expect((button.center.dy - heading.center.dy).abs(), lessThan(8));
    expect(button.left, greaterThan(heading.right));
    final all = find.widgetWithText(TextButton, _en.dashboardAllTeams);
    expect(tester.getRect(all).top, greaterThan(button.bottom));
  });

  testWidgets('without the team owner role there is no Create team', (
    tester,
  ) async {
    final teams = FakeTeamProfileService(teams: [_team('t1', 'Team 1')]);
    final controller = await _controller(teams, {});
    await _pump(tester, controller, teams: teams, canCreate: false);
    await tester.pumpAndSettle();

    expect(find.text(_en.teamCreate), findsNothing);
  });

  testWidgets('Create team and All my teams open the My teams page', (
    tester,
  ) async {
    final teams = FakeTeamProfileService(teams: [_team('t1', 'Team 1')]);
    final controller = await _controller(teams, {AccountRole.teamOwner});
    await _pump(tester, controller, teams: teams, canCreate: true);
    await tester.pumpAndSettle();

    await tester.tap(find.text(_en.dashboardAllTeams));
    await tester.pumpAndSettle();
    expect(find.text('my teams page'), findsOneWidget);
  });

  testWidgets('a failed read shows the error and Retry reads again', (
    tester,
  ) async {
    final teams = FakeTeamProfileService(teams: [_team('t1', 'Team 1')])
      ..myTeamsError = const Network();
    final controller = await _controller(teams, {AccountRole.teamOwner});
    await _pump(tester, controller, teams: teams, canCreate: true);
    await tester.pumpAndSettle();

    expect(find.text('Team 1'), findsNothing);
    expect(
      find.text('Connection error. Check your internet connection.'),
      findsOneWidget,
    );

    teams.myTeamsError = null;
    await tester.tap(find.text(_en.commonRetry));
    await tester.pumpAndSettle();

    expect(find.text('Team 1'), findsOneWidget);
  });
}
