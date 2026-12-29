import '../controllers/session_controller.dart';
import '../domain/feature_flags.dart';
import 'routes.dart';

/// Path prefixes that never wait for the session and are never redirected.
const _alwaysOpenPrefixes = ['/matches/', '/policies/', '/public/'];

/// Characters that never belong in a redirect value: controls, DEL and whitespace.
final _controlOrSpace = RegExp(r'[\x00-\x20\x7F\s]');

/// The auth redirect for [uri] (go_router `redirect`), or null when the location may render.
///
/// Rules (S11, decision 0005):
/// - `/matches/*`, `/public/*`, `/policies/*`, `/dev/gallery`, `/auth/callback` and `/staff/claim` are
///   never redirected, whatever the status. The callback page waits for the session itself (S15); the
///   statistician link page reads its token from the fragment and shows sign-in itself (S109).
/// - Unknown status: every other path goes to `/splash`, carrying the requested path.
/// - `/splash` with a known status resolves to the carried path (or `/`) with the same rules.
/// - Signed in on `/`, `/login` or `/register` goes to `/dashboard`; with [recoveryPending] to
///   `/update-password`. The recovery link lands on `/auth/callback` (no query), which hands over
///   to `/update-password` itself; this rule is the fallback when the link opens on another path.
/// - Signed out on a protected path (`/dashboard`, `/leagues/*`, `/profile`) goes to
///   `/login?redirect=<requested path and query>`.
/// - `/register` goes to `/` when `flags.registerAccount` is off (signed out only).
/// - `/reset-password` and `/update-password` are always reachable (S15 decides the rest).
String? authRedirect(
  SessionStatus status,
  Uri uri,
  FeatureFlags flags, {
  bool recoveryPending = false,
}) {
  final path = uri.path;
  if (_isAlwaysOpen(path)) return null;

  if (status == SessionStatus.unknown) {
    if (path == Routes.splash) return null;
    return '${Routes.splash}?${Routes.redirectQuery}='
        '${Uri.encodeComponent(_requested(uri))}';
  }

  if (path == Routes.splash) {
    final target = _splashTarget(uri);
    return authRedirect(
          status,
          Uri.parse(target),
          flags,
          recoveryPending: recoveryPending,
        ) ??
        target;
  }

  if (status == SessionStatus.signedIn) {
    // Right after an account deletion the landing page renders even while the local session is
    // still there (S134): the controller signs out after the navigation.
    if (path == Routes.landing &&
        uri.queryParameters[Routes.deletedQuery] == '1') {
      return null;
    }
    final isAuthPage =
        path == Routes.landing ||
        path == Routes.login ||
        path == Routes.register;
    if (!isAuthPage) return null;
    if (recoveryPending) return Routes.updatePassword;
    return _signedInTarget(uri);
  }

  if (_isProtected(path)) {
    return '${Routes.login}?${Routes.redirectQuery}='
        '${Uri.encodeComponent(_requested(uri))}';
  }
  if (path == Routes.register && !flags.registerAccount) return Routes.landing;
  return null;
}

/// Validates a redirect value read from a query string (S11, S12).
///
/// Accepts only an in-app absolute path (see [_inAppPath]) that is not `/login`. Returns the raw
/// value when it is accepted, otherwise null.
String? safeRedirectPath(String? raw) {
  final safe = _inAppPath(raw);
  if (safe == null) return null;
  final decoded = Uri.decodeComponent(safe);
  if (_pathOf(safe) == Routes.login || _pathOf(decoded) == Routes.login) {
    return null;
  }
  return safe;
}

/// The shared in-app check behind [safeRedirectPath] and the splash target: one leading `/`, no
/// `//`, no backslash, no scheme or host, no control characters or whitespace, at most 512
/// characters. The value is checked as given and once percent-decoded, so `/%2F%2Fevil.com` is
/// rejected. Returns the raw value when it passes, otherwise null.
String? _inAppPath(String? raw) {
  if (raw == null || raw.isEmpty || raw.length > 512) return null;
  if (!_hasInAppShape(raw)) return null;

  final String decoded;
  try {
    decoded = Uri.decodeComponent(raw);
  } on FormatException {
    return null;
  } on ArgumentError {
    // Truncated or malformed percent escape.
    return null;
  }
  if (!_hasInAppShape(decoded)) return null;

  final uri = Uri.tryParse(raw);
  if (uri == null || Uri.tryParse(decoded) == null) return null;
  if (uri.hasScheme || uri.hasAuthority) return null;
  return raw;
}

bool _hasInAppShape(String value) =>
    value.startsWith('/') &&
    !value.startsWith('//') &&
    !value.contains('\\') &&
    !_controlOrSpace.hasMatch(value);

String? _pathOf(String value) => Uri.tryParse(value)?.path;

/// The path the splash page resolves to once the status is known. Never `/splash` itself.
/// Unlike [safeRedirectPath] it may be `/login`: the carried path is the one the user asked for.
String _splashTarget(Uri uri) {
  final safe = _inAppPath(uri.queryParameters[Routes.redirectQuery]);
  if (safe == null) return Routes.landing;
  if (_pathOf(safe) == Routes.splash) return Routes.landing;
  return safe;
}

/// The requested in-app path with its query string, as go_router reports it.
String _requested(Uri uri) =>
    uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;

bool _isAlwaysOpen(String path) =>
    path == Routes.devGallery ||
    path == Routes.authCallback ||
    // The statistician link page (S109) shows its own sign-in prompt: the fragment token must not be
    // redirected away, because a redirect would drop the fragment.
    path == Routes.staffClaim ||
    _alwaysOpenPrefixes.any(path.startsWith);

bool _isProtected(String path) =>
    path == Routes.dashboard ||
    path == Routes.profile ||
    path == Routes.accountDelete ||
    path == Routes.myTeams ||
    path == Routes.myRefereeing ||
    path == Routes.admin ||
    path.startsWith('/teams/') ||
    path.startsWith('/leagues/') ||
    path == Routes.invitations ||
    path.startsWith('/invitations/');

/// Where a signed-in visitor of `/`, `/login` or `/register` goes (S62). A carried `redirect` (for
/// example the invitation link a signed-out visitor was sent to) wins when it is an in-app path other
/// than the auth pages; otherwise the dashboard.
String _signedInTarget(Uri uri) {
  final carried = safeRedirectPath(uri.queryParameters[Routes.redirectQuery]);
  if (carried == null) return Routes.dashboard;
  final path = _pathOf(Uri.decodeComponent(carried)) ?? '';
  const authPages = {
    Routes.landing,
    Routes.login,
    Routes.register,
    Routes.splash,
  };
  if (authPages.contains(path)) return Routes.dashboard;
  return carried;
}
