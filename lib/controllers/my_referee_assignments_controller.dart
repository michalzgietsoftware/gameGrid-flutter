import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/match_referee.dart';
import '../models/my_referee_assignment.dart';
import '../services/match_referee_service.dart';
import 'base_controller.dart';

/// "My refereeing" (S106): the signed-in referee's pending and confirmed matches, and the answers to them.
///
/// [load] is the first read and the retry. [confirm] accepts a pending match; [decline] declines a pending
/// match or withdraws from a confirmed one (the page asks first). After a successful answer the list is
/// read again, so the screen shows what the server holds. A second answer for the same match while one is
/// in flight returns `Conflict(businessRuleViolation)` without a call.
class MyRefereeAssignmentsController extends ChangeNotifier
    with LoadableController {
  MyRefereeAssignmentsController(this._referees);

  final MatchRefereeService _referees;

  List<MyRefereeAssignment> _all = const [];
  final Set<String> _busy = <String>{};

  /// Matches waiting for the referee's answer, in start order.
  List<MyRefereeAssignment> get pending =>
      List.unmodifiable(_all.where((a) => a.status == RefereeStatus.pending));

  /// Matches the referee has confirmed, in start order.
  List<MyRefereeAssignment> get confirmed =>
      List.unmodifiable(_all.where((a) => a.status == RefereeStatus.confirmed));

  /// True while an answer for [matchId] is in flight.
  bool isBusy(String matchId) => _busy.contains(matchId);

  /// First read, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Accepts the pending assignment of [matchId].
  Future<Result<void>> confirm(String matchId) => _answer(matchId, true);

  /// Declines the pending assignment of [matchId], or withdraws from a confirmed one.
  Future<Result<void>> decline(String matchId) => _answer(matchId, false);

  Future<Result<void>> _answer(String matchId, bool accept) async {
    if (_busy.contains(matchId)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    _busy.add(matchId);
    notifyListeners();
    final result = await _referees.respond(matchId, accept: accept);
    _busy.remove(matchId);
    switch (result) {
      case Ok<void>():
        await run(_fetch, showLoading: false);
        return const Ok<void>(null);
      case Err<void>():
        notifyListeners();
        return result;
    }
  }

  Future<Result<void>> _fetch() async {
    final result = await _referees.myAssignments();
    switch (result) {
      case Ok<List<MyRefereeAssignment>>(:final value):
        _all = value;
        return const Ok<void>(null);
      case Err<List<MyRefereeAssignment>>(:final error):
        return Err(error);
    }
  }
}
