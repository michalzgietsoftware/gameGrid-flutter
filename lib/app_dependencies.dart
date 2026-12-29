import 'package:flutter/widgets.dart';

import 'controllers/account_roles_controller.dart';
import 'controllers/connectivity_controller.dart';
import 'controllers/session_controller.dart';
import 'domain/build_info.dart';
import 'domain/feature_flags.dart';
import 'services/admin_service.dart';
import 'services/auth_service.dart';
import 'services/file_download.dart';
import 'services/invitation_accept_service.dart';
import 'services/invitation_service.dart';
import 'services/league_member_service.dart';
import 'services/league_service.dart';
import 'services/match_live_service.dart';
import 'services/favourite_referee_service.dart';
import 'services/match_referee_service.dart';
import 'services/match_service.dart';
import 'services/preferences_service.dart';
import 'services/remote_config_service.dart';
import 'services/schedule_service.dart';
import 'services/team_profile_service.dart';
import 'services/team_link_service.dart';
import 'services/team_roster_service.dart';
import 'services/statistics_access_service.dart';
import 'services/team_service.dart';

/// Every service the UI may reach, built once in `main.dart` and passed down.
///
/// Holds abstract service interfaces only, so tests substitute fakes. Feature specs add their
/// service interfaces here. There is no service locator: nothing reads this from a global.
class AppDependencies {
  const AppDependencies({
    required this.preferences,
    required this.flags,
    required this.buildInfo,
    required this.auth,
    required this.session,
    required this.leagues,
    required this.teams,
    required this.schedule,
    required this.matches,
    required this.matchLive,
    required this.fileDownload,
    required this.invitations,
    required this.accountRoles,
    this.connectivity,
    this.leagueMembers,
    this.leagueInvitations,
    this.remoteConfig,
    this.teamProfiles,
    this.teamRoster,
    this.teamLinks,
    this.matchReferees,
    this.favouriteReferees,
    this.statisticsAccess,
    this.admin,
    this.siteUrl = '',
  });

  /// Tunable values from the `app_config` table (S91). Null in tests that do not read them.
  final RemoteConfigService? remoteConfig;

  /// Team profiles of the signed-in manager (see `TeamProfileService`, S96). Optional so the existing
  /// test constructions keep compiling; `bootstrapApp` passes the Supabase one. The My teams page and
  /// the team editor (S97) read it.
  final TeamProfileService? teamProfiles;

  /// Roster and staff of a team profile (see `TeamRosterService`, S96). The team editor (S97) reads it.
  final TeamRosterService? teamRoster;

  /// Referee assignments of matches and the referee role (see `MatchRefereeService`, S64). Optional so the
  /// existing test constructions keep compiling; `bootstrapApp` passes the Supabase one. The schedule and the
  /// match page read it.
  final MatchRefereeService? matchReferees;

  /// Favourite referees of a league and the referee search (see `FavouriteRefereeService`, S105). Optional;
  /// `bootstrapApp` passes the Supabase one. The referee picker (S64) reads it.
  final FavouriteRefereeService? favouriteReferees;

  /// Who reads the statistics of a team, and the signed-in user's own grants (see
  /// `StatisticsAccessService`, S112). Optional; `bootstrapApp` passes the Supabase one. The team editor and
  /// the profile read it; without it neither section is built.
  final StatisticsAccessService? statisticsAccess;

  /// The platform admin's panel: account search, account roles, audit log (see `AdminService`, S143).
  /// Optional; `bootstrapApp` passes the Supabase one. The `/admin` page reads it, and only an account with
  /// `platform_admin` gets that far.
  final AdminService? admin;

  /// Links between league entries and team profiles (see `TeamLinkService`, S98). Optional so the existing
  /// test constructions keep compiling; `bootstrapApp` passes the Supabase one. The league Teams tab reads it.
  final TeamLinkService? teamLinks;

  /// Offline banner state and the reconnect hook (S52). Null in tests that do not start it.
  final ConnectivityController? connectivity;

  /// The account roles of the signed-in user (S138, decision 0023): one controller for the app, built
  /// by `bootstrapApp` on `my_account_roles`. The buttons that need a role read it; it holds no role
  /// until its first read.
  final AccountRolesController accountRoles;

  final PreferencesService preferences;

  /// Public site URL (`SITE_URL`, empty when unset). The match page builds the spectator QR from it
  /// (S88); empty means no spectator code.
  final String siteUrl;

  /// Sign-in, registration and password operations (see `AuthService`, S10).
  final AuthService auth;

  /// Who is signed in; started once by `bootstrapApp` when Supabase is configured.
  final SessionController session;

  /// League data for the signed-in owner (see `LeagueService`, S18).
  final LeagueService leagues;

  /// Membership of leagues: members, roles, leave (see `LeagueMemberService`, S58). Optional so the
  /// existing test constructions keep compiling; `bootstrapApp` always passes the Supabase one and the
  /// test helper passes a fake. The league page's Members tab reads it (S123).
  final LeagueMemberService? leagueMembers;

  /// Invitations by e-mail and the pending list (S61). Null in tests that do not use the Members invitations.
  final InvitationService? leagueInvitations;

  /// Team data for a league (see `TeamService`, S25).
  final TeamService teams;

  /// Schedule generation for a league (see `ScheduleService`, S31).
  final ScheduleService schedule;

  /// Match data for a league (see `MatchService`, S33).
  final MatchService matches;

  /// Live state and the owner's referee actions (see `MatchLiveService`, S86).
  final MatchLiveService matchLive;

  /// Saves and prints generated files (S116): the web implementation, a stub elsewhere.
  final FileDownloadService fileDownload;

  /// Accepting a league invitation from its link (see `InvitationAcceptService`, S62).
  final InvitationAcceptService invitations;

  /// Compile-time feature flags for the current environment (see `FeatureFlags.forEnv`).
  final FeatureFlags flags;

  /// Version and environment shown in the footer (see `BuildInfo`, S81).
  final BuildInfo buildInfo;
}

/// Exposes [AppDependencies] to the widget tree. Read it with [Dependencies.of].
class Dependencies extends InheritedWidget {
  const Dependencies({
    super.key,
    required this.dependencies,
    required super.child,
  });

  final AppDependencies dependencies;

  /// The [AppDependencies] of the nearest [Dependencies] ancestor. Throws if there is none.
  static AppDependencies of(BuildContext context) {
    final result = context.dependOnInheritedWidgetOfExactType<Dependencies>();
    assert(result != null, 'No Dependencies ancestor found in the widget tree');
    return result!.dependencies;
  }

  @override
  bool updateShouldNotify(Dependencies oldWidget) =>
      dependencies != oldWidget.dependencies;
}
