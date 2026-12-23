import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/client_origin.dart';
import 'login_controller.dart' show maxExternalErrorLength;
import 'session_controller.dart';

/// Where the callback leads, decided once. Pages map it to a location.
enum AuthCallbackOutcome {
  /// Recovery link and a session: the update password page.
  recovery,

  /// Verification (or any other link) and a session: the dashboard.
  dashboard,

  /// Verification with a client origin (S134) and a session: the return message, no redirect. The
  /// session stays signed in.
  returnToClient,

  /// The provider reported an error, or no session arrived in time: the login page with an error.
  failed,
}

/// Decides where the verification and recovery links end (S15, SCR-AUTH-CALLBACK).
///
/// Supabase puts the link parameters in the query (PKCE) or the fragment (implicit flow). [uri] is
/// read from both. The session itself is handled by supabase_flutter; this controller only waits
/// for the [SessionController] to report it.
class AuthCallbackController extends ChangeNotifier {
  AuthCallbackController(
    this._session, {
    required Uri uri,
    this.timeout = const Duration(seconds: 10),
  }) : _params = _callbackParams(uri) {
    client = ClientOrigin.parse(_params[ClientOrigin.queryKey]);
    _errorDescription = _clip(_params[_errorDescriptionParam]);
    _hasError =
        _params.containsKey(_errorParam) ||
        _params.containsKey(_errorDescriptionParam);
  }

  /// Verification and recovery links carry this value in `type` (set by S14).
  static const String recoveryType = 'recovery';

  static const String _typeParam = 'type';
  static const String _errorParam = 'error';
  static const String _errorDescriptionParam = 'error_description';

  final SessionController _session;

  /// The client app named by `client` on the callback link (S134), or null. A recovery carries it
  /// on to the update password page; a verification shows the return message.
  late final ClientOrigin? client;

  /// How long to wait for a session before the link counts as failed.
  final Duration timeout;

  final Map<String, String> _params;
  late final String? _errorDescription;
  late final bool _hasError;
  Timer? _timer;
  Timer? _settleTimer;
  AuthCallbackOutcome? _outcome;
  bool _started = false;
  bool _disposed = false;

  /// The decided outcome, or null while waiting. Set once and never changed.
  AuthCallbackOutcome? get outcome => _outcome;

  /// The provider's `error_description`, trimmed and clipped to [maxExternalErrorLength]. Untrusted
  /// text: pages show it as plain text. Null when the link carried none.
  String? get errorDescription => _errorDescription;

  /// Starts waiting. Call once; the page calls it after its first frame, because a decided outcome
  /// notifies listeners that navigate.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    if (_hasError) {
      _finish(AuthCallbackOutcome.failed);
      return;
    }
    _session.addListener(_evaluate);
    _timer = Timer(timeout, () => _finish(AuthCallbackOutcome.failed));
    _evaluate();
  }

  /// Recovery when the link says so (`type=recovery`) or the session has the recovery flag. On web
  /// supabase_flutter strips `type` from the URL before the router starts, so the flag is the
  /// reliable signal there.
  bool get _isRecovery =>
      _params[_typeParam] == recoveryType || _session.recoveryPending;

  /// Applies the session status. Unknown keeps waiting; signed out means the link did not produce
  /// a session.
  ///
  /// A recovery is decided at once. A plain `signedIn` waits for a zero-length timer first: the
  /// auth stream replays its events in order (`signedIn`, then `passwordRecovery`), and the
  /// recovery event may still arrive in the same turn of the event loop.
  void _evaluate() {
    if (_outcome != null) return;
    switch (_session.status) {
      case SessionStatus.unknown:
        return;
      case SessionStatus.signedOut:
        _finish(AuthCallbackOutcome.failed);
      case SessionStatus.signedIn:
        if (_isRecovery) {
          _finish(AuthCallbackOutcome.recovery);
        } else {
          _settleTimer ??= Timer(Duration.zero, _decideSignedIn);
        }
    }
  }

  void _decideSignedIn() {
    _settleTimer = null;
    if (_outcome != null) return;
    if (_isRecovery) {
      _finish(AuthCallbackOutcome.recovery);
    } else {
      _finish(
        client == null
            ? AuthCallbackOutcome.dashboard
            : AuthCallbackOutcome.returnToClient,
      );
    }
  }

  void _finish(AuthCallbackOutcome outcome) {
    if (_outcome != null || _disposed) return;
    _outcome = outcome;
    _cancelTimers();
    _session.removeListener(_evaluate);
    notifyListeners();
  }

  void _cancelTimers() {
    _timer?.cancel();
    _timer = null;
    _settleTimer?.cancel();
    _settleTimer = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelTimers();
    _session.removeListener(_evaluate);
    super.dispose();
  }

  /// Query parameters, then fragment parameters for the keys the query does not have.
  static Map<String, String> _callbackParams(Uri uri) {
    final params = <String, String>{};
    try {
      params.addAll(uri.queryParameters);
      if (uri.fragment.contains('=')) {
        for (final entry in Uri.splitQueryString(uri.fragment).entries) {
          params.putIfAbsent(entry.key, () => entry.value);
        }
      }
    } on FormatException {
      // Malformed escapes: keep whatever was read before the error.
    } on ArgumentError {
      // A truncated percent escape: same as above.
    }
    return params;
  }

  static String? _clip(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.length > maxExternalErrorLength
        ? trimmed.substring(0, maxExternalErrorLength)
        : trimmed;
  }
}
