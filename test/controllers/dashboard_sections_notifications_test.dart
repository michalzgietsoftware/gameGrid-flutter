import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/dashboard_sections_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/models/account_role.dart';

import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_league_service.dart';
import '../fakes/fake_match_referee_service.dart';
import '../fakes/fake_team_profile_service.dart';
import '../fakes/fake_team_roster_service.dart';
import '../helpers/test_dependencies.dart';

/// S141: the notifications section belongs to the enum but never to this controller's reads.
void main() {
  Future<DashboardSectionsController> build({
    Set<AccountRole> roles = const {AccountRole.referee},
  }) async {
    final accountRoles = signedInAccountRoles(
      FakeAccountRoleService(roles: roles),
    );
    await accountRoles.refresh();
    final c = DashboardSectionsController(
      accountRoles,
      FakeTeamProfileService(),
      FakeLeagueService(),
      FakeMatchRefereeService(),
      FakeTeamRosterService(),
    );
    await c.load();
    return c;
  }

  test('notifications is never shown and never reads an error', () async {
    final c = await build();

    expect(c.visible, isNot(contains(DashboardSection.notifications)));
    expect(c.stateOf(DashboardSection.notifications), ViewState.idle);
    expect(c.errorOf(DashboardSection.notifications), isNull);
  });

  test(
    'refreshSection re-reads one section without its loading state',
    () async {
      final c = await build(roles: {AccountRole.referee});
      final states = <ViewState>[];
      c.addListener(() => states.add(c.stateOf(DashboardSection.refereeing)));

      await c.refreshSection(DashboardSection.refereeing);

      expect(states, isNot(contains(ViewState.loading)));
      expect(c.stateOf(DashboardSection.refereeing), ViewState.ready);
    },
  );

  test('refreshSection keeps a failed section with its error', () async {
    final accountRoles = signedInAccountRoles(
      FakeAccountRoleService(roles: {AccountRole.referee}),
    );
    await accountRoles.refresh();
    final referees = FakeMatchRefereeService();
    final c = DashboardSectionsController(
      accountRoles,
      FakeTeamProfileService(),
      FakeLeagueService(),
      referees,
      FakeTeamRosterService(),
    );
    await c.load();

    referees.myAssignmentsError = const Network();
    await c.refreshSection(DashboardSection.refereeing);

    expect(c.stateOf(DashboardSection.refereeing), ViewState.error);
    expect(c.errorOf(DashboardSection.refereeing), isA<Network>());
    expect(c.visible, [DashboardSection.refereeing]);
  });
}
