import '../domain/client_origin.dart';

/// URL contract of the app. Paths keep the legacy shapes so old shared links
/// (for example `/matches/<uuid>`) and the QR codes keep working.
abstract class Routes {
  static const String landing = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String resetPassword = '/reset-password';
  static const String updatePassword = '/update-password';

  /// Landing page of the verification and recovery links (S15). Web only: mobile uses the deep link.
  static const String authCallback = '/auth/callback';
  static const String profile = '/profile';

  /// Self-service account deletion (S134, signed in). Reached from the profile page.
  static const String accountDelete = '/account/delete';
  static const String dashboard = '/dashboard';

  /// My teams (S97, signed in): the team profiles the user manages.
  static const String myTeams = '/teams';

  /// My refereeing (S106, signed in): the matches the user is assigned to as a referee.
  static const String myRefereeing = '/referee-assignments';

  /// The admin panel (S143, decision 0024, signed in). Shown to accounts with `platform_admin`; everyone
  /// else gets the not-found view.
  static const String admin = '/admin';

  /// The statistician link landing page (S109, `/staff/claim#t=<token>`). The token is read from the
  /// fragment only, never from the query, so it never reaches a log or a redirect value.
  static const String staffClaim = '/staff/claim';

  /// Route pattern with the `:teamId` path parameter of the team editor (S97).
  static const String teamManage = '/teams/:teamId/manage';

  /// The team editor location for [teamId] (fills [teamManage]).
  static String teamManagePath(String teamId) =>
      '/teams/${Uri.encodeComponent(teamId)}/manage';

  /// Route pattern of the statistics access page of a team (S112): the owner, managers and statisticians
  /// of the team (the page shows the controls to the owner and the statisticians only).
  static const String teamStatistics = '/teams/:teamId/statistics';

  /// The statistics access location for [teamId] (fills [teamStatistics]).
  static String teamStatisticsPath(String teamId) =>
      '/teams/${Uri.encodeComponent(teamId)}/statistics';

  /// Dev-only redirect routes of the static policy pages (S67). Netlify serves the files before
  /// the SPA fallback; the Flutter dev server does not, so these routes replace the document with
  /// `/index.html` of the page (web only, see `PolicyRedirectPage`).
  static const String policyVolleyref = '/policies/volleyref';
  static const String policyVolleyrefPl = '/policies/volleyref/pl';

  /// Dev-only redirect routes of the GameGrid policy pages (S101), same rules as the VolleyRef pages.
  static const String policyGamegrid = '/policies/gamegrid';
  static const String policyGamegridPl = '/policies/gamegrid/pl';

  /// Shown while the session status is unknown (S11). Never a real destination.
  static const String splash = '/splash';

  /// Dev-only component gallery. Registered only when `enableDevGallery` is true (local env).
  static const String devGallery = '/dev/gallery';

  /// Route pattern with the `:leagueId` path parameter.
  static const String league = '/leagues/:leagueId';

  /// The league page location for [leagueId] (fills [league]).
  static String leaguePath(String leagueId) =>
      '/leagues/${Uri.encodeComponent(leagueId)}';

  /// The league page location for [leagueId] with the `?tab=` query of [tab].
  static String leagueTabPath(String leagueId, LeagueTab tab) => Uri(
    path: leaguePath(leagueId),
    queryParameters: {leagueTabQuery: tab.name},
  ).toString();

  /// Route pattern with the `:matchId` path parameter.
  static const String match = '/matches/:matchId';

  /// The match page location for [matchId] (fills [match]).
  static String matchPath(String matchId) =>
      '/matches/${Uri.encodeComponent(matchId)}';

  /// Route pattern with the `:token` path parameter: the league invitation link (S62, the e-mail of
  /// S60 carries `SITE_URL/invitations/<token>`). The token is a secret: it is never logged.
  static const String invitation = '/invitations/:token';

  /// The invitation page without a token (S62): where a finished attempt replaces the link, so the
  /// token leaves the address bar. Shows the result handed over with the navigation.
  static const String invitations = '/invitations';

  /// The invitation page location for [token] (fills [invitation]).
  static String invitationPath(String token) =>
      '/invitations/${Uri.encodeComponent(token)}';

  /// Route pattern with the `:leagueId` path parameter of the public league page (S45).
  static const String publicLeague = '/public/leagues/:leagueId';

  /// The public league page location for [leagueId] (fills [publicLeague]).
  static String publicLeaguePath(String leagueId) =>
      '/public/leagues/${Uri.encodeComponent(leagueId)}';

  /// The public league page location for [leagueId] with the `?tab=` query of [tab] (S168).
  static String publicLeagueTabPath(String leagueId, PublicLeagueTab tab) =>
      Uri(
        path: publicLeaguePath(leagueId),
        queryParameters: {leagueTabQuery: tab.name},
      ).toString();

  /// The parent location of [location], or null when the route has none (the back button of the
  /// content overlay is shown only for a non-null result). League pages return [dashboard]; the
  /// query and the fragment are ignored.
  static String? backPathFor(String location) {
    final segments = Uri.parse(location).pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList();
    // `/leagues/<id>`: the league page and its tabs (the tab is a query, so it is ignored here).
    if (segments.length == 2 && segments[0] == 'leagues') return dashboard;
    return null;
  }

  /// Query parameter that selects a tab on the league page.
  static const String leagueTabQuery = 'tab';

  /// Query parameter that carries the requested in-app path through login and splash (S11, S12).
  static const String redirectQuery = 'redirect';

  /// [path] with the `?redirect=` query of [redirect] when it is not null (S62). The caller passes a
  /// value that already went through `safeRedirectPath`.
  static String withRedirect(String path, String? redirect) => redirect == null
      ? path
      : Uri(path: path, queryParameters: {redirectQuery: redirect}).toString();

  /// [path] with the `?client=` query of [client] when it is not null (S134).
  static String withClient(String path, ClientOrigin? client) => client == null
      ? path
      : Uri(
          path: path,
          queryParameters: {ClientOrigin.queryKey: client.name},
        ).toString();

  /// Query parameter that tells the landing page an account was just deleted (S134, `?deleted=1`).
  static const String deletedQuery = 'deleted';

  /// The landing location after a deletion (S134): `/?deleted=1`, with `client` when it is not null.
  static String landingDeleted(ClientOrigin? client) => Uri(
    path: landing,
    queryParameters: {
      deletedQuery: '1',
      if (client != null) ClientOrigin.queryKey: client.name,
    },
  ).toString();

  /// Query parameter that carries a failure text to the login page (`?error=`, S12).
  static const String errorQuery = 'error';
}

/// Tabs of the league page, selected with `?tab=teams|schedule|standings|members`. Members (S123) is
/// the last tab and exists only for the owner and admins; the page falls back to Teams without it.
enum LeagueTab {
  teams,
  schedule,
  standings,
  members;

  /// Parses the `tab` query value. Missing or unknown values fall back to [teams].
  static LeagueTab fromQuery(String? value) {
    for (final tab in LeagueTab.values) {
      if (tab.name == value) return tab;
    }
    return LeagueTab.teams;
  }
}

/// Tabs of the public league page (S168), selected with `?tab=standings|schedule`.
enum PublicLeagueTab {
  standings,
  schedule;

  /// Parses the `tab` query value. Missing or unknown values fall back to [standings].
  static PublicLeagueTab fromQuery(String? value) {
    for (final tab in PublicLeagueTab.values) {
      if (tab.name == value) return tab;
    }
    return PublicLeagueTab.standings;
  }
}
