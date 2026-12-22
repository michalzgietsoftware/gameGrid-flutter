import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/client_origin.dart';
import '../domain/result.dart';
import '../services/auth_service.dart';

/// Where the account deletion page stands (S134).
enum DeleteAccountState {
  /// Nothing sent yet, or the last attempt was refused for a reason the user can fix.
  idle,

  /// The deletion request is in flight.
  busy,

  /// The password is wrong. Nothing was deleted.
  wrongPassword,

  /// Too many attempts for this account. The password was not checked.
  rateLimited,

  /// Any other failure; [DeleteAccountController.failure] says which.
  failed,

  /// The account is gone and the local session is signed out.
  deleted,
}

/// State and submit of the account deletion page (S134, `/account/delete`). Pages forward the
/// field values and read the state; no logic in views.
///
/// The service re-checks the password on the server and deletes the account only when it is right.
/// [client] is the client app that sent the user here (or null); the page uses it for the landing
/// message after a deletion.
class DeleteAccountController extends ChangeNotifier {
  DeleteAccountController(this._auth, {this.client});

  final AuthService _auth;

  /// The client origin of the page (`?client=`), or null for the plain web flow.
  final ClientOrigin? client;

  String _password = '';
  bool _confirmed = false;
  DeleteAccountState _state = DeleteAccountState.idle;
  AppError? _failure;
  bool _disposed = false;

  String get password => _password;

  /// True when the user ticked the "cannot be undone" checkbox.
  bool get confirmed => _confirmed;

  DeleteAccountState get state => _state;

  /// The failure behind [DeleteAccountState.failed], or null.
  AppError? get failure => _failure;

  bool get isBusy => _state == DeleteAccountState.busy;

  /// True when the submit button may be pressed: a password, the checkbox, and no request in flight
  /// or finished.
  bool get canSubmit =>
      _password.isNotEmpty &&
      _confirmed &&
      _state != DeleteAccountState.busy &&
      _state != DeleteAccountState.deleted;

  void setPassword(String value) {
    _password = value;
    _notify();
  }

  void setConfirmed(bool value) {
    _confirmed = value;
    _notify();
  }

  /// Deletes the account when [canSubmit]; otherwise does nothing (no service call).
  Future<void> submit() async {
    if (!canSubmit) return;
    _state = DeleteAccountState.busy;
    _failure = null;
    _notify();

    final result = await _auth.deleteAccount(_password);
    switch (result) {
      case Ok():
        _state = DeleteAccountState.deleted;
        _notify();
        // The page navigates on this notify. The local sign-out comes after it, and its result does
        // not matter: the server already revoked every session.
        await _auth.signOut();
      case Err(:final error):
        _applyError(error);
        _notify();
    }
  }

  void _applyError(AppError error) {
    switch (error) {
      case Validation(:final fieldErrors)
          when fieldErrors.containsKey('password'):
        _state = DeleteAccountState.wrongPassword;
      case Conflict(:final kind) when kind == ConflictKind.rateLimited:
        _state = DeleteAccountState.rateLimited;
      default:
        _failure = error;
        _state = DeleteAccountState.failed;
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
