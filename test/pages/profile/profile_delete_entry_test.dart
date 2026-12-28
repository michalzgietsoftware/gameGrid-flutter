import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/pages/profile/profile_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_file_download_service.dart';
import '../../fakes/fake_invitation_accept_service.dart';
import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_match_live_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_schedule_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';
import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_team_profile_service.dart';
import '../../fakes/fake_team_roster_service.dart';
import '../../fakes/fake_match_referee_service.dart';

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('the profile page entry opens the account deletion page', (
    tester,
  ) async {
    final auth = FakeAuthService()
      ..currentUser = const AppUser(id: 'user-1', email: 'player@example.com');
    addTearDown(auth.close);
    final deps = AppDependencies(
      teamProfiles: FakeTeamProfileService(),
      teamRoster: FakeTeamRosterService(),
      matchReferees: FakeMatchRefereeService(),
      preferences: FakePreferencesService(),
      accountRoles: signedInAccountRoles(FakeAccountRoleService()),
      flags: const FeatureFlags.allOn(),
      buildInfo: const BuildInfo(version: 'v0.2.0', envName: 'local'),
      auth: auth,
      session: SessionController(auth),
      leagues: FakeLeagueService(),
      teams: FakeTeamService(),
      schedule: FakeScheduleService(),
      matchLive: FakeMatchLiveService(),
      matches: FakeMatchService(),
      fileDownload: FakeFileDownloadService(),
      invitations: FakeInvitationAcceptService(),
    );
    deps.session.start();

    final router = await pumpTestRouter(
      tester,
      deps: deps,
      location: Routes.profile,
      routes: [
        GoRoute(
          path: Routes.profile,
          builder: (context, state) => const ProfilePage(),
        ),
        labelledRoute(Routes.accountDelete, 'delete account page'),
      ],
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, 'Delete account'));
    await tester.pumpAndSettle();

    expect(find.text('delete account page'), findsOneWidget);
    expect(
      router.routeInformationProvider.value.uri.path,
      Routes.accountDelete,
    );
  });
}
