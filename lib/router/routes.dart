/// URL contract of the app. Paths keep the legacy shapes so old shared links
/// (for example `/matches/<uuid>`) and the QR codes keep working.
abstract class Routes {
  static const String landing = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String resetPassword = '/reset-password';
  static const String updatePassword = '/update-password';
  static const String profile = '/profile';
  static const String dashboard = '/dashboard';
  static const String policyVolleyref = '/policies/volleyref';
  static const String policyVolleyrefPl = '/policies/volleyref/pl';

  /// Dev-only component gallery. Registered only when `enableDevGallery` is true (local env).
  static const String devGallery = '/dev/gallery';

  /// Route pattern with the `:leagueId` path parameter.
  static const String league = '/leagues/:leagueId';

  /// Route pattern with the `:matchId` path parameter.
  static const String match = '/matches/:matchId';

  /// Query parameter that selects a tab on the league page.
  static const String leagueTabQuery = 'tab';
}

/// Tabs of the league page, selected with `?tab=teams|schedule|standings`.
enum LeagueTab {
  teams,
  schedule,
  standings;

  /// Parses the `tab` query value. Missing or unknown values fall back to [teams].
  static LeagueTab fromQuery(String? value) {
    for (final tab in LeagueTab.values) {
      if (tab.name == value) return tab;
    }
    return LeagueTab.teams;
  }
}
