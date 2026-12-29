import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/account_roles_controller.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/services/preferences_service.dart';

import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_admin_service.dart';
import '../fakes/fake_auth_service.dart';
import '../fakes/fake_file_download_service.dart';
import '../fakes/fake_invitation_accept_service.dart';
import '../fakes/fake_invitation_service.dart';
import '../fakes/fake_match_live_service.dart';
import '../fakes/fake_match_referee_service.dart';
import '../fakes/fake_league_member_service.dart';
import '../fakes/fake_league_service.dart';
import '../fakes/fake_preferences_service.dart';
import '../fakes/fake_remote_config_service.dart';
import '../fakes/fake_match_service.dart';
import '../fakes/fake_schedule_service.dart';
import '../fakes/fake_team_profile_service.dart';
import '../fakes/fake_team_roster_service.dart';
import '../fakes/fake_statistics_access_service.dart';
import '../fakes/fake_team_link_service.dart';
import '../fakes/fake_team_service.dart';

/// The roles a test account holds unless a test passes its own (organizer, team owner and referee).
Set<AccountRole> defaultTestAccountRoles() => {
  AccountRole.organizer,
  AccountRole.teamOwner,
  AccountRole.referee,
};

/// An [AccountRolesController] over [service] for a signed-in user. It has its own started session, so the
/// app's session (and the router) stay as the test set them up.
AccountRolesController signedInAccountRoles(FakeAccountRoleService service) {
  final auth = FakeAuthService()
    ..currentUser = const AppUser(id: 'user-1', email: 'user@example.com');
  final session = SessionController(auth)..start();
  return AccountRolesController(service, session);
}

/// [AppDependencies] built from fakes: [FakeAuthService] with an unstarted [SessionController] on it,
/// [FakeLeagueService], [FakeLeagueMemberService], [FakeTeamService], [FakeScheduleService],
/// [FakeMatchService] and [FakeMatchLiveService] and [FakeFileDownloadService] (pass them to inspect or
/// preload).
AppDependencies fakeDependencies({
  required PreferencesService preferences,
  required FeatureFlags flags,
  required BuildInfo buildInfo,
  FakeLeagueService? leagues,
  FakeLeagueMemberService? leagueMembers,
  FakeTeamService? teams,
  FakeScheduleService? schedule,
  FakeMatchService? matches,
  FakeMatchLiveService? matchLive,
  FakeFileDownloadService? fileDownload,
  FakeInvitationAcceptService? invitations,
  FakeInvitationService? leagueInvitations,
  FakeRemoteConfigService? remoteConfig,
  FakeTeamProfileService? teamProfiles,
  FakeTeamRosterService? teamRoster,
  FakeTeamLinkService? teamLinks,
  FakeMatchRefereeService? matchReferees,
  FakeStatisticsAccessService? statisticsAccess,
  FakeAccountRoleService? accountRoles,
  FakeAdminService? admin,
  String siteUrl = '',
}) {
  final auth = FakeAuthService();
  return AppDependencies(
    preferences: preferences,
    siteUrl: siteUrl,
    flags: flags,
    buildInfo: buildInfo,
    auth: auth,
    session: SessionController(auth),
    leagues: leagues ?? FakeLeagueService(),
    leagueMembers: leagueMembers ?? FakeLeagueMemberService(),
    teams: teams ?? FakeTeamService(),
    schedule: schedule ?? FakeScheduleService(),
    matches: matches ?? FakeMatchService(),
    matchLive: matchLive ?? FakeMatchLiveService(),
    fileDownload: fileDownload ?? FakeFileDownloadService(),
    invitations: invitations ?? FakeInvitationAcceptService(),
    leagueInvitations: leagueInvitations ?? FakeInvitationService(),
    remoteConfig: remoteConfig ?? FakeRemoteConfigService(),
    teamProfiles: teamProfiles ?? FakeTeamProfileService(),
    teamRoster: teamRoster ?? FakeTeamRosterService(),
    teamLinks: teamLinks ?? FakeTeamLinkService(),
    matchReferees: matchReferees ?? FakeMatchRefereeService(),
    statisticsAccess: statisticsAccess,
    admin: admin ?? FakeAdminService(),
    accountRoles: signedInAccountRoles(
      accountRoles ?? FakeAccountRoleService(roles: defaultTestAccountRoles()),
    ),
  );
}

/// Dependencies for widget tests that mount the whole app tree (as `main.dart` does).
AppDependencies testAppDependencies({
  String version = 'v0.1.2',
  String envName = 'local',
  FakeLeagueService? leagues,
  FakeLeagueMemberService? leagueMembers,
  FakeTeamService? teams,
  FakeScheduleService? schedule,
  FakeMatchService? matches,
  FakeMatchLiveService? matchLive,
  FakeFileDownloadService? fileDownload,
  FakeInvitationService? leagueInvitations,
  FakeRemoteConfigService? remoteConfig,
  FakeTeamProfileService? teamProfiles,
  FakeTeamRosterService? teamRoster,
  FakeTeamLinkService? teamLinks,
  FakeMatchRefereeService? matchReferees,
  FakeAccountRoleService? accountRoles,
  FakeAdminService? admin,
  String siteUrl = '',
}) => fakeDependencies(
  preferences: FakePreferencesService(),
  siteUrl: siteUrl,
  flags: const FeatureFlags.allOn(),
  buildInfo: BuildInfo(version: version, envName: envName),
  leagues: leagues,
  leagueMembers: leagueMembers,
  teams: teams,
  schedule: schedule,
  matches: matches,
  matchLive: matchLive,
  fileDownload: fileDownload,
  leagueInvitations: leagueInvitations,
  remoteConfig: remoteConfig,
  teamProfiles: teamProfiles,
  teamRoster: teamRoster,
  teamLinks: teamLinks,
  matchReferees: matchReferees,
  accountRoles: accountRoles,
  admin: admin,
);
