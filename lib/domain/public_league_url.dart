import '../router/routes.dart';
import 'match_public_url.dart';

/// The absolute public URL of a league page, `<siteUrl>/public/leagues/<leagueId>` (S115).
///
/// Same rules as [matchPublicUrl]: a trailing slash on [siteUrl] is dropped through [siteBaseUrl],
/// and the caller checks that [siteUrl] is set before showing a share button.
String publicLeagueUrl(String siteUrl, String leagueId) =>
    '${siteBaseUrl(siteUrl)}${Routes.publicLeaguePath(leagueId)}';
