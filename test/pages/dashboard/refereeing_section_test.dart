import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/dashboard_sections_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/match_referee.dart';
import 'package:game_grid/models/my_referee_assignment.dart';
import 'package:game_grid/pages/dashboard/refereeing_section.dart';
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

MyRefereeAssignment _assignment(
  String id, {
  RefereeStatus status = RefereeStatus.pending,
}) => MyRefereeAssignment(
  matchId: id,
  leagueName: 'Winter Cup',
  seasonName: 'Season 2027',
  homeTeamName: 'Home $id',
  awayTeamName: 'Away $id',
  scheduledAt: DateTime.utc(2027, 3, 1, 18),
  status: status,
);

Future<DashboardSectionsController> _controller(
  FakeMatchRefereeService referees,
) async {
  final accountRoles = signedInAccountRoles(
    FakeAccountRoleService(roles: {AccountRole.referee}),
  );
  await accountRoles.refresh();
  final controller = DashboardSectionsController(
    accountRoles,
    FakeTeamProfileService(),
    FakeLeagueService(),
    referees,
    FakeTeamRosterService(),
  );
  await controller.load();
  return controller;
}

Future<GoRouter> _pump(
  WidgetTester tester,
  DashboardSectionsController controller,
  FakeMatchRefereeService referees,
) {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.9.1', envName: 'local'),
    matchReferees: referees,
  );
  return pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.dashboard,
    routes: [
      GoRoute(
        path: Routes.dashboard,
        builder: (context, state) => Scaffold(
          body: ListView(children: [RefereeingSection(controller: controller)]),
        ),
      ),
      labelledRoute(Routes.myRefereeing, 'my refereeing page'),
    ],
  );
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('a pending assignment shows Confirm and Decline', (tester) async {
    final referees = FakeMatchRefereeService()..myRows = [_assignment('m1')];
    final controller = await _controller(referees);
    await _pump(tester, controller, referees);
    await tester.pumpAndSettle();

    expect(find.text('Home m1 vs Away m1'), findsOneWidget);
    expect(find.textContaining('Winter Cup'), findsOneWidget);
    expect(find.text(_en.myRefereeingConfirm), findsOneWidget);
    expect(find.text(_en.myRefereeingDecline), findsOneWidget);
  });

  testWidgets('Confirm answers the assignment from the dashboard', (
    tester,
  ) async {
    final referees = FakeMatchRefereeService()..myRows = [_assignment('m1')];
    final controller = await _controller(referees);
    await _pump(tester, controller, referees);
    await tester.pumpAndSettle();

    await tester.tap(find.text(_en.myRefereeingConfirm));
    await tester.pumpAndSettle();

    expect(referees.recorder.countOf('respond'), 1);
    expect(
      controller.assignmentsPreview.single.status,
      RefereeStatus.confirmed,
    );
    // A confirmed match has no answer buttons any more.
    expect(find.text(_en.myRefereeingConfirm), findsNothing);
    expect(find.text(_en.myRefereeingDecline), findsNothing);
  });

  testWidgets('a confirmed match is listed without buttons', (tester) async {
    final referees = FakeMatchRefereeService()
      ..myRows = [_assignment('m1', status: RefereeStatus.confirmed)];
    final controller = await _controller(referees);
    await _pump(tester, controller, referees);
    await tester.pumpAndSettle();

    expect(find.text('Home m1 vs Away m1'), findsOneWidget);
    expect(find.text(_en.myRefereeingConfirm), findsNothing);
  });

  testWidgets('All assignments opens My refereeing', (tester) async {
    final referees = FakeMatchRefereeService()..myRows = [_assignment('m1')];
    final controller = await _controller(referees);
    await _pump(tester, controller, referees);
    await tester.pumpAndSettle();

    await tester.tap(find.text(_en.dashboardAllAssignments));
    await tester.pumpAndSettle();
    expect(find.text('my refereeing page'), findsOneWidget);
  });

  testWidgets('a held referee role without assignments shows the empty text', (
    tester,
  ) async {
    final referees = FakeMatchRefereeService();
    final controller = await _controller(referees);
    await _pump(tester, controller, referees);
    await tester.pumpAndSettle();

    expect(find.text(_en.dashboardRefereeingEmpty), findsOneWidget);
    expect(find.text(_en.dashboardAllAssignments), findsOneWidget);
  });
}
