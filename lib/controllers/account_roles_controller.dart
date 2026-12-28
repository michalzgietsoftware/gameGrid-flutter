import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/account_role.dart';
import '../services/account_role_service.dart';
import 'session_controller.dart';

/// The account roles of the signed-in user (S138, decision 0023), read once per session.
///
/// Reads the roles when a user signs in, clears them on sign-out and reads them again on [refresh]
/// (the app calls it on resume and after a refused action). A failed read keeps the previous set and
/// [loaded] stays as it was; [has] is false until the first successful read (safe default). The
/// database stays the boundary: buttons only mirror these roles.
class AccountRolesController extends ChangeNotifier {
  AccountRolesController(this._service, this._session) {
    _session.addListener(_onSessionChanged);
    _onSessionChanged();
  }

  final AccountRoleService _service;
  final SessionController _session;

  Set<AccountRole> _roles = const {};
  bool _loaded = false;
  AppError? _error;

  /// The user whose roles are held, or null while signed out.
  String? _userId;

  /// Bumped on every user change, so a read that started for another user is dropped.
  int _generation = 0;
  bool _disposed = false;

  /// The roles of the signed-in user; empty while signed out or before the first read.
  Set<AccountRole> get roles => _roles;

  /// True after the first successful read for the current session.
  bool get loaded => _loaded;

  /// The error of the last read that failed before any read succeeded, or null. The dashboard shows it
  /// with Retry (refresh). Cleared by the next successful read.
  AppError? get error => _error;

  bool has(AccountRole role) => _roles.contains(role);

  /// Reads the roles again for the signed-in user. Does nothing while signed out.
  Future<void> refresh() async {
    if (_disposed || _userId == null) return;
    final generation = _generation;
    final result = await _service.myRoles();
    if (_disposed || generation != _generation) return;
    switch (result) {
      case Ok<Set<AccountRole>>(:final value):
        _roles = Set.unmodifiable(value);
        _loaded = true;
        _error = null;
        notifyListeners();
      case Err<Set<AccountRole>>(:final error):
        // An Err keeps the previous set; the buttons stay as they were. Before the first success the
        // error is kept for the screen to show.
        if (!_loaded) {
          _error = error;
          notifyListeners();
        }
    }
  }

  void _onSessionChanged() {
    if (_disposed) return;
    final userId = _session.status == SessionStatus.signedIn
        ? _session.user?.id
        : null;
    // A token refresh keeps the same user: nothing to read again.
    if (userId == _userId) return;
    _userId = userId;
    _generation++;
    _roles = const {};
    _loaded = false;
    _error = null;
    notifyListeners();
    if (userId != null) unawaited(refresh());
  }

  @override
  void dispose() {
    _disposed = true;
    _session.removeListener(_onSessionChanged);
    super.dispose();
  }
}
