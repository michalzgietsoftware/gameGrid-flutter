import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/league_rules.dart';
import '../domain/result.dart';
import '../domain/validators/league_validators.dart';
import '../models/league.dart';
import '../services/league_service.dart';

/// Start date edit of one league (S132), used by the league page header.
///
/// [updateStartDate] checks the state rule ([LeagueRules.canEditStartDate]) and the day rule
/// ([LeagueValidators.startDate], the same as the create form) before any service call. A refused
/// day gives `Validation({'startDate': 'startDatePast'})`; a refused state gives
/// `Conflict(leagueStateForbidsStartDateChange)`. [isSaving] is true while the request is in flight;
/// a second call meanwhile returns at once. Notifications after [dispose] are dropped.
class LeagueStartDateController extends ChangeNotifier {
  LeagueStartDateController(
    this._leagues,
    this._rules, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final LeagueService _leagues;
  final LeagueRules _rules;
  final DateTime Function() _clock;

  bool _saving = false;
  bool _disposed = false;

  /// True while an update is in flight.
  bool get isSaving => _saving;

  /// Sets the start date of [league] to the calendar day [day] at the league start hour (the same
  /// instant as the create form). Returns the updated league.
  Future<Result<League>> updateStartDate(League league, DateTime day) async {
    if (_saving) return const Err(Conflict(ConflictKind.businessRuleViolation));
    if (!_rules.canEditStartDate(league)) {
      return Err(
        Conflict(
          _rules.startDateBlocker(league) ??
              ConflictKind.leagueStateForbidsStartDateChange,
        ),
      );
    }
    final dayError = LeagueValidators.startDate(day, now: _clock());
    if (dayError != null) {
      return Err(Validation({'startDate': dayError.name}, null));
    }
    _saving = true;
    _notify();
    try {
      return await _leagues.updateStartDate(
        league.id,
        LeagueValidators.leagueStartInstant(day),
      );
    } catch (e) {
      return Err(Unknown(e));
    } finally {
      _saving = false;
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
