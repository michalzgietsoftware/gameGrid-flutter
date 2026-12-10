import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/validators/auth_validators.dart';
import '../services/auth_service.dart';

/// Which failure the login banner reports. Pages map it to localised text.
enum LoginBanner { invalidCredentials, network, unknown }

/// Longest `?error=` text shown in the banner. The value comes from the URL, so it is clipped.
const int maxExternalErrorLength = 200;

/// State and submit of the login form (S12). Pages forward the field values; no logic in views.
///
/// [externalError] is the `?error=` value of the URL (for example a failed email link). It is
/// shown as given, so pages render it as plain text. It is cleared by the next [submit].
class LoginController extends ChangeNotifier {
  LoginController(this._auth, {String? externalError})
    : _externalError = _clip(externalError);

  final AuthService _auth;
  AuthFieldError? _emailError;
  AuthFieldError? _passwordError;
  LoginBanner? _banner;
  String? _externalError;
  bool _submitting = false;
  bool _disposed = false;

  AuthFieldError? get emailError => _emailError;
  AuthFieldError? get passwordError => _passwordError;

  /// The failure of the last submit, or null.
  LoginBanner? get banner => _banner;

  /// The `?error=` text, clipped to [maxExternalErrorLength], or null.
  String? get externalError => _externalError;

  bool get isSubmitting => _submitting;

  /// Validates, then signs in. Returns true when the user is signed in.
  ///
  /// Invalid input sets the field errors and makes no service call. A call while another submit is
  /// in flight returns false and changes nothing.
  Future<bool> submit(String email, String password) async {
    if (_submitting) return false;
    final trimmedEmail = email.trim();
    _emailError = AuthValidators.email(trimmedEmail);
    _passwordError = AuthValidators.loginPassword(password);
    _banner = null;
    _externalError = null;
    if (_emailError != null || _passwordError != null) {
      _notify();
      return false;
    }

    _submitting = true;
    _notify();
    final result = await _auth.signIn(trimmedEmail, password);
    _submitting = false;

    return result.when(
      ok: (_) {
        _notify();
        return true;
      },
      err: (error) {
        _banner = switch (error) {
          Validation() => LoginBanner.invalidCredentials,
          Network() => LoginBanner.network,
          _ => LoginBanner.unknown,
        };
        _notify();
        return false;
      },
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  static String? _clip(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.length > maxExternalErrorLength
        ? trimmed.substring(0, maxExternalErrorLength)
        : trimmed;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
