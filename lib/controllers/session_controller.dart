import 'dart:async';

import 'package:flutter/foundation.dart';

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

  /// Signs out. The state change arrives through the `signedOut` event.
  Future<void> signOut() async {
    await _auth.signOut();
  }

  /// Clears the recovery flag once the password has been set (used by the update-password screen).
  void clearRecoveryPending() => _set(_status, _user, false);

  void _onEvent(AuthEvent event) {
    switch (event) {
      case AuthEvent.signedIn:
        _set(SessionStatus.signedIn, _auth.currentUser, _recoveryPending);
      case AuthEvent.signedOut:
        _set(SessionStatus.signedOut, null, false);
      case AuthEvent.passwordRecovery:
        _set(SessionStatus.signedIn, _auth.currentUser, true);
      case AuthEvent.tokenRefreshed:
        _set(_status, _auth.currentUser, _recoveryPending);
    }
  }

  void _set(SessionStatus status, AppUser? user, bool recoveryPending) {
    if (_disposed) return;
    if (status == _status &&
        user == _user &&
        recoveryPending == _recoveryPending) {
      return;
    }
    _status = status;
    _user = user;
    _recoveryPending = recoveryPending;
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
