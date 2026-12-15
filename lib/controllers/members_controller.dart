import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/league_member.dart';
import '../services/league_member_service.dart';
import 'base_controller.dart';

/// Members tab of the league page (S123): the members of one league and the owner's changes to them.
///
/// [load] reads the list (`list_league_members`) and is the retry; it shows [ViewState.loading]. [add],
/// [changeRole] and [remove] call the service and, on success, reload the list silently. A failed
/// change returns its error and keeps the list; a failed reload after a successful change keeps the
/// list and sets [refreshError]. A second change for the same member (or a second add) while one is in
/// flight returns `Conflict(businessRuleViolation)` without a call.
///
/// [callerRole] is the signed-in user's role, given by the page. The controller applies no role rules:
/// the page shows the controls through `LeagueRules`, and the RPCs of S122 decide.
class MembersController extends ChangeNotifier with LoadableController {
  MembersController(this._service, this.leagueId, {required this.callerRole});

  final LeagueMemberService _service;
  final String leagueId;

  /// The signed-in user's role in [leagueId] (owner or admin when the tab is shown).
  final LeagueRole callerRole;

  List<LeagueMember> _members = const <LeagueMember>[];
  AppError? _refreshError;
  bool _adding = false;
  final Set<String> _busyUserIds = <String>{};

  /// The members, owner first (the order of the service). Unmodifiable.
  List<LeagueMember> get members => List.unmodifiable(_members);

  /// True while the first load or a retry is in flight.
  bool get loading => state == ViewState.loading;

  /// The error of the last background reload that failed after a change, or null. The list stays.
  AppError? get refreshError => _refreshError;

  /// True while an add call is in flight.
  bool get isAdding => _adding;

  /// True while a role change or a removal of [userId] is in flight.
  bool isBusy(String userId) => _busyUserIds.contains(userId);

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Adds the confirmed account with [email] as [role] (owner only; the RPC decides). The address is
  /// trimmed here as well. Ok reloads the list.
  Future<Result<void>> add(String email, LeagueRole role) async {
    if (_adding) return const Err(Conflict(ConflictKind.businessRuleViolation));
    _adding = true;
    notifyListeners();
    final result = await _service.addByEmail(leagueId, email.trim(), role);
    _adding = false;
    if (result is Ok<void>) {
      await _reload();
    } else {
      notifyListeners();
    }
    return result;
  }

  /// Sets the role of [userId] to [role] (admin or viewer). Ok reloads the list.
  Future<Result<void>> changeRole(String userId, LeagueRole role) =>
      _mutate(userId, () => _service.changeRole(leagueId, userId, role));

  /// Removes [userId] from the league. Ok reloads the list.
  Future<Result<void>> remove(String userId) =>
      _mutate(userId, () => _service.remove(leagueId, userId));

  /// Removes the signed-in user's own membership (any member but the owner). The list is not reloaded
  /// here: the caller leaves the league's screens.
  Future<Result<void>> leave() => _service.leave(leagueId);

  Future<Result<void>> _fetch() async {
    final result = await _service.list(leagueId);
    return switch (result) {
      Ok<List<LeagueMember>>(:final value) => _apply(value),
      Err<List<LeagueMember>>(:final error) => Err<void>(error),
    };
  }

  Result<void> _apply(List<LeagueMember> value) {
    _members = value;
    _refreshError = null;
    return const Ok<void>(null);
  }

  Future<Result<void>> _mutate(
    String userId,
    Future<Result<void>> Function() call,
  ) async {
    if (!_busyUserIds.add(userId)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    notifyListeners();
    final result = await call();
    _busyUserIds.remove(userId);
    if (result is Ok<void>) {
      await _reload();
    } else {
      notifyListeners();
    }
    return result;
  }

  /// Silent reload after a change. Keeps the list on failure and records the error.
  Future<void> _reload() async {
    final result = await _service.list(leagueId);
    switch (result) {
      case Ok<List<LeagueMember>>(:final value):
        _apply(value);
      case Err<List<LeagueMember>>(:final error):
        _refreshError = error;
    }
    notifyListeners();
  }
}
