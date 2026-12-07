import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../domain/validators/auth_validators.dart';
import '../services/auth_service.dart';

/// Which failure the change password banner reports. Pages map it to localised text.
enum ChangePasswordBanner { network, unknown }

/// Field name the service uses for a wrong current password.
const String _oldPasswordField = 'oldPassword';

/// State and submit of the change password form (S16, SCR-PROFILE). Pages forward the field
/// values; no logic in views.
///
/// The service re-checks the current password, updates the password and signs the user out. On
/// success [succeeded] is true; the sign-out moves the app to the login page (see the S16 spec).
class ChangePasswordController extends ChangeNotifier {
  ChangePasswordController(this._auth);

  final AuthService _auth;
  AuthFieldError? _currentError;
  AuthFieldError? _passwordError;
  AuthFieldError? _confirmError;
  bool _currentWrong = false;
  int _currentWrongCount = 0;
  ChangePasswordBanner? _banner;
  bool _submitting = false;
  bool _succeeded = false;
  bool _disposed = false;

  /// Field error of the current password when it is empty.
  AuthFieldError? get currentError => _currentError;

  /// True when the last submit was rejected because the current password is wrong.
  bool get currentWrong => _currentWrong;

  /// Number of wrong-current-password results so far. The page clears its field each time this
  /// grows.
  int get currentWrongCount => _currentWrongCount;

  AuthFieldError? get passwordError => _passwordError;
  AuthFieldError? get confirmError => _confirmError;

  /// The failure of the last submit, or null.
  ChangePasswordBanner? get banner => _banner;

  bool get isSubmitting => _submitting;

  /// True after the password was changed. The service has signed the user out.
  bool get succeeded => _succeeded;

  /// Validates, then changes the password. Invalid input sets the field errors and makes no
  /// service call. A call while a submit is in flight, or after success, changes nothing.
  Future<void> submit({
    required String oldPassword,
    required String newPassword,
    required String confirm,
  }) async {
    if (_submitting || _succeeded) return;
    _currentError = AuthValidators.currentPassword(oldPassword);
    _passwordError = AuthValidators.password(newPassword);
    _confirmError = AuthValidators.confirmPassword(newPassword, confirm);
    _currentWrong = false;
    _banner = null;
    if (_currentError != null ||
        _passwordError != null ||
        _confirmError != null) {
      _notify();
      return;
    }

    _submitting = true;
    _notify();
    final result = await _auth.changePassword(oldPassword, newPassword);
    _submitting = false;

    switch (result) {
      case Ok():
        _succeeded = true;
      case Err(:final error):
        _applyError(error);
    }
    _notify();
  }

  void _applyError(AppError error) {
    switch (error) {
      case Validation(:final fieldErrors)
          when fieldErrors.containsKey(_oldPasswordField):
        _currentWrong = true;
        _currentWrongCount++;
      case Network():
        _banner = ChangePasswordBanner.network;
      default:
        _banner = ChangePasswordBanner.unknown;
    }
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
