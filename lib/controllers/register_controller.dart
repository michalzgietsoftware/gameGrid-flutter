import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/client_origin.dart';
import '../domain/validators/auth_validators.dart';
import '../services/auth_service.dart';

/// Which failure the register banner reports. Pages map it to localised text.
enum RegisterBanner { emailAlreadyRegistered, network, unknown }

/// State and submit of the register form (S13). Pages forward the field values; no logic in views.
///
/// A sign-up that needs email verification and one that signs the user in both end in
/// [succeeded]. There is no automatic navigation: the page shows the "check your inbox" state.
class RegisterController extends ChangeNotifier {
  RegisterController(this._auth, {this.client});

  final AuthService _auth;

  /// The client app of the visit (`?client=`, S134), passed to the sign-up. Null for the plain flow.
  final ClientOrigin? client;

  AuthFieldError? _emailError;
  AuthFieldError? _passwordError;
  AuthFieldError? _confirmError;
  RegisterBanner? _banner;
  bool _submitting = false;
  bool _succeeded = false;
  String? _submittedEmail;
  bool _disposed = false;

  AuthFieldError? get emailError => _emailError;
  AuthFieldError? get passwordError => _passwordError;
  AuthFieldError? get confirmError => _confirmError;

  /// The failure of the last submit, or null.
  RegisterBanner? get banner => _banner;

  bool get isSubmitting => _submitting;

  /// True after the account was created (verification email sent or signed in).
  bool get succeeded => _succeeded;

  /// The trimmed email the account was created for. Set only when [succeeded].
  String? get submittedEmail => _submittedEmail;

  /// Validates, then signs up. Invalid input sets the field errors and makes no service call. A call
  /// while a submit is in flight, or after success, changes nothing.
  Future<void> submit({
    required String email,
    required String password,
    required String confirm,
  }) async {
    if (_submitting || _succeeded) return;
    final trimmedEmail = email.trim();
    _emailError = AuthValidators.email(trimmedEmail);
    _passwordError = AuthValidators.password(password);
    _confirmError = AuthValidators.confirmPassword(password, confirm);
    _banner = null;
    if (_emailError != null ||
        _passwordError != null ||
        _confirmError != null) {
      _notify();
      return;
    }

    _submitting = true;
    _notify();
    final result = await _auth.signUp(trimmedEmail, password, client: client);
    _submitting = false;

    result.when(
      ok: (_) {
        _succeeded = true;
        _submittedEmail = trimmedEmail;
      },
      err: (error) {
        _banner = switch (error) {
          Conflict(kind: ConflictKind.emailAlreadyRegistered) =>
            RegisterBanner.emailAlreadyRegistered,
          Network() => RegisterBanner.network,
          _ => RegisterBanner.unknown,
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
