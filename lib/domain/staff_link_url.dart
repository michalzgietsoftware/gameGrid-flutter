import '../router/routes.dart';

import 'match_public_url.dart';

/// Format of a statistician link token as the database issues it: 48 lowercase hex characters. The
/// check accepts any base64url-like token of a sane length, so the format can change without breaking
/// the page, and rejects everything that is not a token.
final RegExp _tokenShape = RegExp(r'^[A-Za-z0-9_-]{16,128}$');

/// The invitation link of a statistician entry, `<siteUrl>/staff/claim#t=<token>` (S109). The token is
/// in the fragment, so the web server never receives it. The caller checks that [siteUrl] is set.
String staffLinkUrl(String siteUrl, String token) =>
    '${siteBaseUrl(siteUrl)}${Routes.staffClaim}#t=$token';

/// The token of a statistician link from the URL [fragment] (`t=<token>`), or null when the fragment
/// has no valid token. The fragment is parsed here only; the result is never logged.
String? staffClaimTokenFromFragment(String fragment) {
  if (!fragment.contains('=')) return null;
  final token = Uri.splitQueryString(fragment)['t'];
  if (token == null || !_tokenShape.hasMatch(token)) return null;
  return token;
}
