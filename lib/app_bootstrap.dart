import 'app_dependencies.dart';
import 'controllers/account_roles_controller.dart';
import 'controllers/connectivity_controller.dart';
import 'controllers/locale_controller.dart';
import 'controllers/session_controller.dart';
import 'domain/app_env.dart';
import 'domain/build_info.dart';
import 'domain/feature_flags.dart';
import 'services/app_config.dart';
import 'services/file_download_factory.dart';
import 'services/supabase/supabase_account_role_service.dart';
import 'services/supabase/supabase_admin_service.dart';
import 'services/supabase/supabase_connectivity_probe.dart';
import 'services/supabase/supabase_favourite_referee_service.dart';
import 'services/supabase/supabase_match_referee_service.dart';
import 'services/preferences_service.dart';
import 'services/supabase/supabase_auth_service.dart';
import 'services/supabase/supabase_invitation_accept_service.dart';
import 'services/supabase/supabase_invitation_service.dart';
import 'services/supabase/supabase_league_member_service.dart';
import 'services/supabase/supabase_league_service.dart';
import 'services/supabase/supabase_match_live_service.dart';
import 'services/supabase/supabase_match_service.dart';
import 'services/supabase/supabase_profile_service.dart';
import 'services/supabase/supabase_remote_config_service.dart';
import 'services/supabase/supabase_schedule_service.dart';
import 'services/supabase/supabase_team_link_service.dart';
import 'services/supabase/supabase_team_profile_service.dart';
import 'services/supabase/supabase_statistics_access_service.dart';
import 'services/supabase/supabase_team_roster_service.dart';
import 'services/supabase/supabase_team_service.dart';
import 'services/supabase_provider.dart';

/// Everything `main()` hands to the widget tree, built by [bootstrapApp].
class AppBootstrap {
  const AppBootstrap({
    required this.config,
    required this.dependencies,
    required this.localeController,
    required this.supabase,
    required this.enableDevGallery,
  });

  final AppConfig config;

  /// Services and flags, exposed to the tree through `Dependencies`.
  final AppDependencies dependencies;

  /// Already loaded with the persisted language override.
  final LocaleController localeController;

  /// Null while the configuration is invalid (Supabase is then not initialised).
  final SupabaseProvider? supabase;

  /// Whether `/dev/gallery` is registered (see [isDevGalleryEnabled]).
  final bool enableDevGallery;
}

/// The dev gallery exists only in the `local` environment (S79).
bool isDevGalleryEnabled(AppConfig config) => config.env == AppEnv.local;

/// Initialises Supabase from a validated config. Tests pass a fake.
typedef SupabaseInitializer = Future<SupabaseProvider> Function(
  AppConfig config,
);

/// Builds the app's dependencies and loads the stored locale. Pure wiring, no widgets.
///
/// Supabase is initialised only when [config] validates; otherwise the app shows
/// `ConfigErrorPage`. Feature flags follow `config.env` (unknown or missing: all off).
Future<AppBootstrap> bootstrapApp({
  required AppConfig config,
  required PreferencesService preferences,
  SupabaseInitializer initializeSupabase = SupabaseProvider.initialize,
}) async {
  final supabase = config.validate().isEmpty
      ? await initializeSupabase(config)
      : null;
  // Without Supabase the provider is never read: the auth service then reports no session.
  final provider = supabase ?? SupabaseProvider();
  final auth = SupabaseAuthService(provider: provider, siteUrl: config.siteUrl);
  // The locale controller stores the language for signed-in users in profiles.preferred_locale (S104).
  final localeController = LocaleController(
    preferences,
    profiles: SupabaseProfileService(
      provider: provider,
      currentUserId: () => auth.currentUser?.id,
    ),
    auth: auth,
  );
  await localeController.load();
  final session = SessionController(auth);
  // The account roles of the signed-in user are read on sign-in and cleared on sign-out (S138).
  final accountRoles = AccountRolesController(
    SupabaseAccountRoleService(provider: provider),
    session,
  );
  // The league service reads the owner through the auth service and the client on every call.
  final leagues = SupabaseLeagueService(
    provider: provider,
    currentUserId: () => auth.currentUser?.id,
  );
  final leagueMembers = SupabaseLeagueMemberService(
    provider: provider,
    currentUserId: () => auth.currentUser?.id,
  );
  final invitations = SupabaseInvitationAcceptService(
    provider: provider,
    currentUserId: () => auth.currentUser?.id,
  );
  final teams = SupabaseTeamService(provider: provider);
  final teamLinks = SupabaseTeamLinkService(
    provider: provider,
    currentUserId: () => auth.currentUser?.id,
  );
  final schedule = SupabaseScheduleService(provider: provider);
  final matches = SupabaseMatchService(
    provider: provider,
    currentUserId: () => auth.currentUser?.id,
  );
  final matchLive = SupabaseMatchLiveService(provider: provider);
  // A service's Unauthenticated ends the session once (S52).
  provider.onUnauthenticated = session.expire;
  final connectivity = ConnectivityController(
    SupabaseConnectivityProbe(
      supabaseUrl: config.supabaseUrl,
      anonKey: config.supabaseAnonKey,
    ),
  );
  // A request that failed with Network triggers a probe at once (S52).
  provider.onNetworkFailure = connectivity.onNetworkFailure;
  if (supabase != null) {
    session.start();
    connectivity.start();
  }
  return AppBootstrap(
    config: config,
    dependencies: AppDependencies(
      preferences: preferences,
      siteUrl: config.siteUrl,
      flags: FeatureFlags.forEnv(config.env),
      buildInfo: BuildInfo(version: config.appVersion, envName: config.envName),
      auth: auth,
      session: session,
      leagues: leagues,
      leagueMembers: leagueMembers,
      leagueInvitations: SupabaseInvitationService(
        provider: provider,
        currentUserId: () => auth.currentUser?.id,
      ),
      teams: teams,
      teamLinks: teamLinks,
      schedule: schedule,
      matches: matches,
      matchLive: matchLive,
      fileDownload: createFileDownloadService(),
      invitations: invitations,
      connectivity: connectivity,
      accountRoles: accountRoles,
      remoteConfig: SupabaseRemoteConfigService(provider: provider),
      teamProfiles: SupabaseTeamProfileService(
        provider: provider,
        currentUserId: () => auth.currentUser?.id,
      ),
      teamRoster: SupabaseTeamRosterService(provider: provider),
      statisticsAccess: SupabaseStatisticsAccessService(provider: provider),
      admin: SupabaseAdminService(provider: provider),
      matchReferees: SupabaseMatchRefereeService(provider: provider),
      favouriteReferees: SupabaseFavouriteRefereeService(
        provider: provider,
        currentUserId: () => auth.currentUser?.id,
      ),
    ),
    localeController: localeController,
    supabase: supabase,
    enableDevGallery: isDevGalleryEnabled(config),
  );
}
