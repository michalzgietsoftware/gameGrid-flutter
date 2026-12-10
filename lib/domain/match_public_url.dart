import '../router/routes.dart';

/// The absolute public URL of a match page, `<siteUrl>/matches/<matchId>` (S88, spectator QR).
///
/// A trailing slash on [siteUrl] is dropped, so the result has exactly one slash before the path.
/// The caller checks that [siteUrl] is set: an empty value gives a relative path, not a URL to share.
String matchPublicUrl(String siteUrl, String matchId) =>
    '${siteBaseUrl(siteUrl)}${Routes.matchPath(matchId)}';

/// [siteUrl] without its trailing slashes (`SITE_URL` may end with one). Shared by every absolute
/// link GameGrid builds (S88 spectator URL, S86 referee URL).
String siteBaseUrl(String siteUrl) => siteUrl.replaceFirst(RegExp(r'/+$'), '');
