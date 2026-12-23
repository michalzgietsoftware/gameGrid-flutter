import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../services/match_referee_service.dart';
import 'base_controller.dart';

/// The "I am a referee" switch of the profile (S64, `set_referee_capability`).
///
/// [load] reads the server state and is the retry. [setEnabled] calls the RPC and then reads the state
/// again, so the switch shows what the server holds. While a call is in flight the switch is busy and a
/// second change returns `Conflict(businessRuleViolation)` without a call.
class RefereeCapabilityController extends ChangeNotifier
    with LoadableController {
  RefereeCapabilityController(this._service);

  final MatchRefereeService _service;

  bool _enabled = false;
  bool _saving = false;
  AppError? _saveError;

  /// The referee role as the server holds it (false until loaded).
  bool get enabled => _enabled;

  /// True while a change is in flight.
  bool get saving => _saving;

  /// The error of the last change (the RPC or the read back), or null. The switch keeps the server state.
  AppError? get saveError => _saveError;

  /// First read, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Turns the referee role on or off, then reads the state back.
  Future<Result<void>> setEnabled(bool on) async {
    if (_saving) return const Err(Conflict(ConflictKind.businessRuleViolation));
    _saving = true;
    notifyListeners();
    final result = await _service.setRefereeCapability(on);
    if (result is Err<void>) {
      _saving = false;
      _saveError = result.error;
      notifyListeners();
      return result;
    }
    final read = await _service.hasRefereeCapability();
    _saving = false;
    switch (read) {
      case Ok<bool>(:final value):
        _enabled = value;
        _saveError = null;
        notifyListeners();
        return const Ok<void>(null);
      case Err<bool>(:final error):
        _saveError = error;
        notifyListeners();
        return Err(error);
    }
  }

  Future<Result<void>> _fetch() async {
    final result = await _service.hasRefereeCapability();
    switch (result) {
      case Ok<bool>(:final value):
        _enabled = value;
        return const Ok<void>(null);
      case Err<bool>(:final error):
        return Err(error);
    }
  }
}
