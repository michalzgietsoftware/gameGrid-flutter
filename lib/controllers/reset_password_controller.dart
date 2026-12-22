import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/client_origin.dart';
import '../domain/validators/auth_validators.dart';
import '../services/auth_service.dart';

/// Which failure the reset banner reports. Pages map it to localised text.
enum ResetBanner { network, unknown }

/// State and submit of the reset password request form (S14). Pages forward the field value; no
/// logic in views.
///
/// The service answers the same way for known and unknown emails, so [sent] carries no
/// information about whether the account exists. The page shows one fixed message for both.
class ResetPasswordController extends ChangeNotifier {
  ResetPasswordController(this._auth, {this.client});

  final AuthService _auth;

  /// The client app of the visit (`?client=`, S134), passed to the reset link. Null for the plain flow.
  final ClientOrigin? client;

  AuthFieldError? _emailError;
  ResetBanner? _banner;
  bool _submitting = false;
  bool _sent = false;
  bool _disposed = false;

  AuthFieldError? get emailError => _emailError;

  /// The failure of the last submit, or null.
  ResetBanner? get banner => _banner;

  bool get isSubmitting => _submitting;

  /// True after the request was accepted. The form is then replaced by the success message.
  bool get sent => _sent;

  /// Validates, then requests the reset email. Invalid input sets [emailError] and makes no
  /// service call. A call while a submit is in flight, or after success, changes nothing.
  Future<void> submit(String email) async {
    if (_submitting || _sent) return;
    final trimmedEmail = email.trim();
    _emailError = AuthValidators.email(trimmedEmail);
    _banner = null;
    if (_emailError != null) {
      _notify();
      return;
    }

    _submitting = true;
    _notify();
    final result = await _auth.requestPasswordReset(
      trimmedEmail,
      client: client,
    );
    _submitting = false;

    result.when(
      ok: (_) {
        _sent = true;
      },
      err: (error) {
        _banner = switch (error) {
          Network() => ResetBanner.network,
          _ => ResetBanner.unknown,
        };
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
