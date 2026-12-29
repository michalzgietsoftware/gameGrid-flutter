import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/account_role.dart';
import '../services/match_referee_service.dart';
import 'account_roles_controller.dart';

/// The referee status of the profile (S64, S138): read-only, taken from the account roles. Only the
/// platform owner grants the referee role (decision 0023), so the profile offers one change: [withdraw],
/// which calls `set_referee_capability(false)` (declines the open assignments) and then reads the account
/// roles again. A failed withdrawal keeps the status and sets [error].
class RefereeCapabilityController extends ChangeNotifier {
  RefereeCapabilityController(this._service, this._roles) {
    _roles.addListener(_onRolesChanged);
  }

  final MatchRefereeService _service;
  final AccountRolesController _roles;

  bool _saving = false;
  AppError? _error;
  bool _disposed = false;

  /// True when the account holds the referee role. False until the account roles are read.
  bool get held => _roles.has(AccountRole.referee);

  /// True once the account roles are read; the profile shows the status only from then on.
  bool get loaded => _roles.loaded;

  /// True while the withdrawal is in flight.
  bool get saving => _saving;

  /// The error of the last withdrawal, or null.
  AppError? get error => _error;

  /// Withdraws the referee role, then reads the account roles again. A second call while one is in
  /// flight returns `Conflict(businessRuleViolation)` without a call.
  Future<Result<void>> withdraw() async {
    if (_saving) return const Err(Conflict(ConflictKind.businessRuleViolation));
    _saving = true;
    _error = null;
    _notify();
    final result = await _service.withdrawRefereeCapability();
    if (result case Err<void>(:final error)) {
      _saving = false;
      _error = error;
      _notify();
      return result;
    }
    await _roles.refresh();
    _saving = false;
    _notify();
    return const Ok<void>(null);
  }

  void _onRolesChanged() => _notify();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _roles.removeListener(_onRolesChanged);
    super.dispose();
  }
}
