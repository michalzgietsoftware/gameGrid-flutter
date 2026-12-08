import '../router/routes.dart';

/// The absolute public URL of a match page, `<siteUrl>/matches/<matchId>` (S88, spectator QR).
///
/// A trailing slash on [siteUrl] is dropped, so the result has exactly one slash before the path.
/// The caller checks that [siteUrl] is set: an empty value gives a relative path, not a URL to share.
String matchPublicUrl(String siteUrl, String matchId) {
  final base = siteUrl.replaceFirst(RegExp(r'/+$'), '');
  return '$base${Routes.matchPath(matchId)}';
}
