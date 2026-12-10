import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/league_rules.dart';
import '../domain/result.dart';
import '../models/league.dart';
import '../services/league_service.dart';

/// Delete and archive of one league from the dashboard (S23).
///
/// Each action takes the league id and its status (the dashboard card has a `LeagueSummary`, not a
/// `League`). A state that forbids the action yields `Err(Conflict(...))` from [LeagueRules] before
/// any service call. Feature flags are not checked here: the page shows the buttons only when the
/// flags allow them.
///
/// [busyIds] holds the ids with a request in flight. A second call for a busy id returns at once
/// without a service call; different ids run in parallel. Notifications after [dispose] are dropped.
class LeagueActionsController extends ChangeNotifier {
  LeagueActionsController(this._leagues, this._rules);

  final LeagueService _leagues;
  final LeagueRules _rules;

  final Set<String> _busy = {};
  bool _disposed = false;

  /// The league ids with a delete or archive request in flight (read-only view).
  Set<String> get busyIds => UnmodifiableSetView(_busy);

  /// Deletes the league. PLANNED only; other statuses return `Conflict(leagueStateForbidsDelete)`.
  Future<Result<void>> delete(String leagueId, LeagueStatus status) => _run(
    leagueId,
    _rules.deleteBlockerForStatus(status),
    () => _leagues.delete(leagueId),
  );

  /// Archives the league. PLANNED is refused with `Conflict(leagueStateForbidsArchive)`.
  Future<Result<void>> archive(String leagueId, LeagueStatus status) => _run(
    leagueId,
    _rules.archiveBlockerForStatus(status),
    () => _leagues.archive(leagueId),
  );

  Future<Result<void>> _run(
    String leagueId,
    ConflictKind? blocker,
    Future<Result<void>> Function() call,
  ) async {
    if (blocker != null) return Err(Conflict(blocker));
    // The page disables the buttons while busy; this guard only stops a duplicate call that slips past.
    if (_busy.contains(leagueId)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    _busy.add(leagueId);
    _notify();
    try {
      return await call();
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
