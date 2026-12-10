import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/schedule_options.dart';
import '../services/schedule_service.dart';

/// Schedule generation for the league detail page (S31; the button and locked states are S32; the
/// options are chosen in the S84 dialog).
///
/// [generate] runs one regeneration at a time: a call while one is in flight returns
/// `Err(Conflict(businessRuleViolation))` without a service call. On success [lastCreated] holds the
/// match count and [error] is cleared; on failure [error] holds the error and [lastCreated] is kept.
/// Notifications after [dispose] are dropped, so a slow call that finishes late does not throw.
class ScheduleController extends ChangeNotifier {
  ScheduleController(this._service);

  final ScheduleService _service;

  bool _isGenerating = false;
  AppError? _error;
  int? _lastCreated;
  bool _disposed = false;

  /// True while a generate request is in flight.
  bool get isGenerating => _isGenerating;

  /// The error of the last generate call, or null after a success.
  AppError? get error => _error;

  /// The number of matches the last successful generate created, or null before one.
  int? get lastCreated => _lastCreated;

  /// Regenerates the schedule of [leagueId] with [options] (see `ScheduleService.generate` for the
  /// errors).
  Future<Result<int>> generate(String leagueId, ScheduleOptions options) async {
    if (_isGenerating) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    _isGenerating = true;
    _notify();
    try {
      final result = await _service.generate(leagueId, options: options);
      switch (result) {
        case Ok<int>(:final value):
          _lastCreated = value;
          _error = null;
        case Err<int>(:final error):
          _error = error;
      }
      return result;
    } catch (e) {
      final error = Unknown(e);
      _error = error;
      return Err(error);
    } finally {
      _isGenerating = false;
      _notify();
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
