import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/league.dart';
import '../services/league_service.dart';

/// Public or private switch of one league (S87), used by the dashboard card and the league page.
///
/// [setPublic] sends the new flag through [LeagueService.setPublic] and returns the updated league.
/// [busyIds] holds the ids with a request in flight. A second call for a busy id returns at once with
/// `Conflict(businessRuleViolation)` and no service call; different ids run in parallel. Notifications
/// after [dispose] are dropped.
class LeagueVisibilityController extends ChangeNotifier {
  LeagueVisibilityController(this._leagues);

  final LeagueService _leagues;

  final Set<String> _busy = {};
  bool _disposed = false;

  /// The league ids with a visibility request in flight (read-only view).
  Set<String> get busyIds => UnmodifiableSetView(_busy);

  /// Sets the league public ([value] true) or private. The caller keeps the old value on an [Err].
  Future<Result<League>> setPublic(String leagueId, bool value) async {
    // The page disables the switch while busy; this guard only stops a duplicate call that slips past.
    if (_busy.contains(leagueId)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    _busy.add(leagueId);
    _notify();
    try {
      return await _leagues.setPublic(leagueId, value);
    } catch (e) {
      return Err(Unknown(e));
    } finally {
      _busy.remove(leagueId);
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
