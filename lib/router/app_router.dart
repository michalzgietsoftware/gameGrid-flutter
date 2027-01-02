import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../controllers/accept_invitation_controller.dart';
import '../controllers/locale_controller.dart';
import '../controllers/staff_link_token_store.dart';
import '../domain/client_origin.dart';
import '../pages/admin/admin_page.dart';
import '../pages/auth/auth_callback_page.dart';
import '../pages/account/delete_account_page.dart';
import '../pages/auth/login_page.dart';
import '../pages/auth/register_page.dart';
import '../pages/auth/reset_password_page.dart';
import '../pages/auth/update_password_page.dart';
import '../pages/dashboard/dashboard_page.dart';
import '../pages/dev_gallery_page.dart';
import '../pages/invitations/accept_invitation_page.dart';
import '../pages/landing_page.dart';
import '../pages/league/league_detail_page.dart';
import '../pages/match/match_page.dart';
import '../pages/not_found_page.dart';
import '../pages/policy/policy_redirect_page.dart';
import '../pages/profile/profile_page.dart';
import '../pages/public/public_league_page.dart';
import '../pages/referee/my_referee_assignments_page.dart';
import '../pages/splash_page.dart';
import '../pages/teams/accept_staff_link_page.dart';
import '../pages/teams/my_teams_page.dart';
import '../pages/teams/team_editor_page.dart';
import '../pages/teams/statistics_access_page.dart';
import 'routes.dart';

/// Same shape as go_router's redirect callback. The auth guard (S11) supplies one.
typedef RedirectFn = FutureOr<String?> Function(
  BuildContext context,
  GoRouterState state,
);

/// Builds the app router with the full legacy route table.
///
/// Every route has a screen. The policy pages (`/policies/volleyref*`) are static HTML files in
/// `web/policies/` served before the app (S67); the routes here only redirect the Flutter dev web
/// server to the files (`PolicyRedirectPage`, web only, 404 elsewhere). [refresh] re-runs
/// [redirect] when it notifies (the auth session in S11). Unknown paths show [NotFoundPage].
///
/// [redirect] is the auth guard (`authRedirect`, S11), wired in `lib/app.dart`.
///
/// [enableDevGallery] registers `/dev/gallery` (S79). It is false in every
/// environment except `local`, where the route does not exist at all (404).
GoRouter createRouter({
  Listenable? refresh,
  RedirectFn? redirect,
  bool enableDevGallery = false,
  LocaleController? localeController,
}) {
  assert(
    !enableDevGallery || localeController != null,
    'The dev gallery needs the LocaleController for its language toggle',
  );
  // One store for the life of the router: the statistician link token survives the sign-in redirect
  // in memory, never in the query string (S109).
  final staffLinkTokens = StaffLinkTokenStore();
  return GoRouter(
    refreshListenable: refresh,
    redirect: redirect,
    errorBuilder: (context, state) => const NotFoundPage(),
    routes: [
      GoRoute(
        path: Routes.splash,
        builder: (context, state) => const SplashPage(),
      ),
      if (enableDevGallery)
        GoRoute(
          path: Routes.devGallery,
          builder: (context, state) =>
              DevGalleryPage(localeController: localeController!),
        ),
      // Only reachable when the configuration is valid: the app shows
      // ConfigErrorPage for every route otherwise (see GameGridApp).
      GoRoute(
        path: Routes.landing,
        builder: (context, state) => LandingPage(
          deleted: state.uri.queryParameters[Routes.deletedQuery] == '1',
          client: ClientOrigin.parse(
            state.uri.queryParameters[ClientOrigin.queryKey],
          ),
        ),
      ),
      GoRoute(
        path: Routes.policyVolleyref,
        builder: (context, state) =>
            const PolicyRedirectPage(target: '/policies/volleyref/index.html'),
      ),
      GoRoute(
        path: Routes.policyVolleyrefPl,
        builder: (context, state) => const PolicyRedirectPage(
          target: '/policies/volleyref/pl/index.html',
        ),
      ),
      GoRoute(
        path: Routes.policyGamegrid,
        builder: (context, state) =>
            const PolicyRedirectPage(target: '/policies/gamegrid/index.html'),
      ),
      GoRoute(
        path: Routes.policyGamegridPl,
        builder: (context, state) => const PolicyRedirectPage(
          target: '/policies/gamegrid/pl/index.html',
        ),
      ),
      GoRoute(
        path: Routes.login,
        builder: (context, state) => LoginPage(
          redirect: state.uri.queryParameters[Routes.redirectQuery],
          error: state.uri.queryParameters[Routes.errorQuery],
        ),
      ),
      GoRoute(
        path: Routes.register,
        builder: (context, state) => RegisterPage(
          redirect: state.uri.queryParameters[Routes.redirectQuery],
          client: ClientOrigin.parse(
            state.uri.queryParameters[ClientOrigin.queryKey],
          ),
        ),
      ),
      GoRoute(
        path: Routes.resetPassword,
        builder: (context, state) => ResetPasswordPage(
          client: ClientOrigin.parse(
            state.uri.queryParameters[ClientOrigin.queryKey],
          ),
        ),
      ),
      GoRoute(
        path: Routes.updatePassword,
        builder: (context, state) => UpdatePasswordPage(
          client: ClientOrigin.parse(
            state.uri.queryParameters[ClientOrigin.queryKey],
          ),
        ),
      ),
      GoRoute(
        path: Routes.authCallback,
        builder: (context, state) => AuthCallbackPage(uri: state.uri),
      ),
      GoRoute(
        path: Routes.invitation,
        builder: (context, state) =>
            AcceptInvitationPage(token: state.pathParameters['token']),
      ),
      GoRoute(
        path: Routes.invitations,
        builder: (context, state) => AcceptInvitationPage(
          initialOutcome: state.extra is InvitationOutcome
              ? state.extra as InvitationOutcome
              : null,
        ),
      ),
      GoRoute(
        path: Routes.staffClaim,
        builder: (context, state) => AcceptStaffLinkPage(
          store: staffLinkTokens,
          fragment: state.uri.fragment,
        ),
      ),
      GoRoute(
        path: Routes.profile,
        builder: (context, state) =>
            ProfilePage(localeController: localeController),
      ),
      GoRoute(
        path: Routes.accountDelete,
        builder: (context, state) => DeleteAccountPage(
          client: ClientOrigin.parse(
            state.uri.queryParameters[ClientOrigin.queryKey],
          ),
        ),
      ),
      GoRoute(
        path: Routes.dashboard,
        builder: (context, state) => const DashboardPage(),
      ),
      GoRoute(
        path: Routes.myTeams,
        builder: (context, state) => const MyTeamsPage(),
      ),
      GoRoute(
        path: Routes.myRefereeing,
        builder: (context, state) => const MyRefereeAssignmentsPage(),
      ),
      GoRoute(
        path: Routes.admin,
        builder: (context, state) => const AdminPage(),
      ),
      GoRoute(
        path: Routes.teamManage,
        builder: (context, state) =>
            TeamEditorPage(teamProfileId: state.pathParameters['teamId']!),
      ),
      GoRoute(
        path: Routes.teamStatistics,
        builder: (context, state) => StatisticsAccessPage(
          teamProfileId: state.pathParameters['teamId']!,
        ),
      ),
      GoRoute(
        path: Routes.league,
        builder: (context, state) => LeagueDetailPage(
          leagueId: state.pathParameters['leagueId']!,
          tab: LeagueTab.fromQuery(
            state.uri.queryParameters[Routes.leagueTabQuery],
          ),
        ),
      ),
      GoRoute(
        path: Routes.match,
        builder: (context, state) =>
            MatchPage(matchId: state.pathParameters['matchId']!),
      ),
      GoRoute(
        path: Routes.publicLeague,
        builder: (context, state) => PublicLeaguePage(
          leagueId: state.pathParameters['leagueId']!,
          tab: PublicLeagueTab.fromQuery(
            state.uri.queryParameters[Routes.leagueTabQuery],
          ),
        ),
      ),
    ],
  );
}
