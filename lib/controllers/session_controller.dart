import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/result.dart';
import '../models/app_user.dart';
import '../models/auth_models.dart';
import '../services/auth_service.dart';

/// Whether anyone is signed in. [unknown] until the first auth event (or a stored session) is seen.
enum SessionStatus { unknown, signedIn, signedOut }

/// Single source of truth for "who is logged in". Listens to [AuthService.events].
///
/// Call [start] once at startup. A stored session makes the status signedIn right away; otherwise
/// the status stays [SessionStatus.unknown] until the initial session event arrives.
class SessionController extends ChangeNotifier {
  SessionController(this._auth);

  final AuthService _auth;
  StreamSubscription<AuthEvent>? _subscription;
  SessionStatus _status = SessionStatus.unknown;
  AppUser? _user;
  bool _recoveryPending = false;
  bool _expired = false;
  bool _expiring = false;
  bool _disposed = false;

  SessionStatus get status => _status;

  /// The signed-in user, or null when signed out or unknown.
  AppUser? get user => _user;

  /// True after a password-recovery link was opened, until [clearRecoveryPending] or sign-out.
  bool get recoveryPending => _recoveryPending;

  /// Reads the stored session and subscribes to auth events. Call once.
  void start() {
    if (_subscription != null) return;
    final current = _auth.currentUser;
    if (current != null) {
      _set(SessionStatus.signedIn, current, _recoveryPending);
    }
    _subscription = _auth.events.listen(
      _onEvent,
      // Stream errors do not change the session; the next event brings the state back in sync.
      onError: (Object _) {},
    );
  }

  /// Signs out. On success the signed-out state is applied at once (S17), so a navigation right
  /// after the call does not see a stale session; the `signedOut` event then changes nothing.
  Future<Result<void>> signOut() async {
    final result = await _auth.signOut();
    if (result is Ok<void>) {
      _set(SessionStatus.signedOut, null, false, expired: false);
    }
    return result;
  }

  /// True when the session ended because a service answered Unauthenticated (S52). The login page
  /// shows the reason while it is set. Cleared by the next sign-in and by a manual sign-out.
  bool get sessionExpired => _expired;

  /// Ends the session after a service answered Unauthenticated (S52). Several services can fail at
  /// once, so only the first call signs out; later calls return at once. A failed sign-out request
  /// still ends the local session: the user lands on login with [sessionExpired] set.
  Future<void> expire() async {
    if (_disposed || _expiring || _status == SessionStatus.signedOut) return;
    _expiring = true;
    try {
      await _auth.signOut();
    } catch (_) {
      // Best effort: the local state below is what the router reads.
    } finally {
      _expiring = false;
    }
    _set(SessionStatus.signedOut, null, false, expired: true);
  }

  /// Clears the recovery flag once the password has been set (used by the update-password screen).
  void clearRecoveryPending() => _set(_status, _user, false);

  void _onEvent(AuthEvent event) {
    switch (event) {
      case AuthEvent.signedIn:
        _set(
          SessionStatus.signedIn,
          _auth.currentUser,
          _recoveryPending,
          expired: false,
        );
      case AuthEvent.signedOut:
        _set(SessionStatus.signedOut, null, false);
      case AuthEvent.passwordRecovery:
        _set(SessionStatus.signedIn, _auth.currentUser, true, expired: false);
      case AuthEvent.tokenRefreshed:
        _set(_status, _auth.currentUser, _recoveryPending);
    }
  }

  /// Applies a state change and notifies once when something changed. [expired] null keeps the flag.
  void _set(
    SessionStatus status,
    AppUser? user,
    bool recoveryPending, {
    bool? expired,
  }) {
    if (_disposed) return;
    final nextExpired = expired ?? _expired;
    if (status == _status &&
        user == _user &&
        recoveryPending == _recoveryPending &&
        nextExpired == _expired) {
      return;
    }
    _status = status;
    _user = user;
    _recoveryPending = recoveryPending;
    _expired = nextExpired;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
    _subscription = null;
    super.dispose();
  }
}
