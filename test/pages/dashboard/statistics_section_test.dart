import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/dashboard_sections_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/staff_link.dart';
import 'package:game_grid/pages/dashboard/statistics_section.dart';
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

StaffLink _link(String teamId, String name) => StaffLink(
  personId: 'person-$teamId',
  teamProfileId: teamId,
  teamName: name,
  linkedAt: DateTime.utc(2026, 1, 1),
  isActive: true,
);

Future<GoRouter> _pump(WidgetTester tester, List<StaffLink> links) async {
  final roster = FakeTeamRosterService()..staffLinks = links;
  final accountRoles = signedInAccountRoles(
    FakeAccountRoleService(roles: {AccountRole.statistician}),
  );
  await accountRoles.refresh();
  final controller = DashboardSectionsController(
    accountRoles,
    FakeTeamProfileService(),
    FakeLeagueService(),
    FakeMatchRefereeService(),
    roster,
  );
  await controller.load();
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.9.1', envName: 'local'),
    teamRoster: roster,
  );
  return pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.dashboard,
    routes: [
      GoRoute(
        path: Routes.dashboard,
        builder: (context, state) => Scaffold(
          body: ListView(children: [StatisticsSection(controller: controller)]),
        ),
      ),
      labelledRoute(Routes.teamStatistics, 'statistics page'),
    ],
  );
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('lists the teams the statistician keeps statistics for', (
    tester,
  ) async {
    await _pump(tester, [_link('t1', 'Sharks'), _link('t2', 'Eagles')]);
    await tester.pumpAndSettle();

    expect(find.text('Sharks'), findsOneWidget);
    expect(find.text('Eagles'), findsOneWidget);
  });

  testWidgets('a team opens its statistics page', (tester) async {
    final router = await _pump(tester, [_link('t1', 'Sharks')]);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sharks'));
    await tester.pumpAndSettle();

    expect(currentLocation(router), '/teams/t1/statistics');
    expect(find.text('statistics page'), findsOneWidget);
  });

  testWidgets('a held statistician role without teams shows the empty text', (
    tester,
  ) async {
    await _pump(tester, []);
    await tester.pumpAndSettle();

    expect(
      find.text(AppLocalizationsEn().dashboardStatisticsEmpty),
      findsOneWidget,
    );
  });
}
