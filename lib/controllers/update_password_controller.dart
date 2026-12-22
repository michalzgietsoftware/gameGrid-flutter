import 'package:flutter/foundation.dart';

import '../controllers/session_controller.dart';
import '../domain/app_error.dart';
import '../domain/client_origin.dart';
import '../domain/validators/auth_validators.dart';
import '../services/auth_service.dart';

/// Which failure the update password banner reports. Pages map it to localised text.
enum UpdatePasswordBanner { network, unknown }

/// State and submit of the update password form (S15, SCR-UPDATE-PW). Pages forward the field
/// values; no logic in views.
///
/// The form runs on the session of the recovery link. It does not need `recoveryPending`: the guard
/// leaves `/update-password` public. Without a session (or with an expired link) the service
/// rejects the change (`Validation` or `Unauthenticated`), and [linkExpired] is set instead of a
/// banner.
class UpdatePasswordController extends ChangeNotifier {
  UpdatePasswordController(this._auth, this._session, {this.client});

  final AuthService _auth;
  final SessionController _session;

  /// The client app of the recovery link (`?client=`, S134). Null for the plain flow.
  final ClientOrigin? client;
  AuthFieldError? _passwordError;
  AuthFieldError? _confirmError;
  UpdatePasswordBanner? _banner;
  bool _submitting = false;
  bool _succeeded = false;
  bool _linkExpired = false;
  bool _disposed = false;

  AuthFieldError? get passwordError => _passwordError;
  AuthFieldError? get confirmError => _confirmError;

  /// The failure of the last submit (other than an expired link), or null.
  UpdatePasswordBanner? get banner => _banner;

  bool get isSubmitting => _submitting;

  /// True after the password was changed. The session stays signed in.
  bool get succeeded => _succeeded;

  /// True after the password was changed in a client-origin flow (S134): the page shows the return
  /// message instead of moving on to the dashboard.
  bool get returnToClient => _succeeded && client != null;

  /// True when there is no valid recovery session: the page shows the expired-link text instead
  /// of the form.
  bool get linkExpired => _linkExpired;

  /// Validates, then sets the new password. Invalid input sets the field errors and makes no
  /// service call. A call while a submit is in flight, or after success, changes nothing.
  ///
  /// On success the recovery flag of the session is cleared.
  Future<void> submit({
    required String password,
    required String confirm,
  }) async {
    if (_submitting || _succeeded) return;
    _passwordError = AuthValidators.password(password);
    _confirmError = AuthValidators.confirmPassword(password, confirm);
    _banner = null;
    if (_passwordError != null || _confirmError != null) {
      _notify();
      return;
    }

    _submitting = true;
    _notify();
    final result = await _auth.setNewPassword(password);
    _submitting = false;

    result.when(
      ok: (_) {
        _succeeded = true;
        _session.clearRecoveryPending();
      },
      err: (error) {
        switch (error) {
          case Validation() || Unauthenticated():
            _linkExpired = true;
          case Network():
            _banner = UpdatePasswordBanner.network;
          default:
            _banner = UpdatePasswordBanner.unknown;
        }
      },
    );
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
