import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/result_proposal.dart';
import '../services/match_service.dart';
import 'base_controller.dart';
import 'league_revision.dart';

/// The approval of one referee result (S107): loads the pending proposal, approves it or rejects it.
///
/// [load] reads the pending proposal (owner and admin only; the database decides) and is the retry.
/// [approve] counts the result and bumps [revision] so the standings refresh (S41). [reject] leaves the
/// match unfinished: the caller then offers the normal result dialog. One approve or reject is in flight
/// at a time; a second call returns `Conflict(businessRuleViolation)` without a call. After an Ok the
/// proposal is gone ([proposal] is null).
class ResultApprovalController extends ChangeNotifier with LoadableController {
  ResultApprovalController(this.matchId, this._matches, this.revision);

  final String matchId;
  final MatchService _matches;

  /// Bumped once after an approval, so the league page refreshes its standings and schedule.
  final LeagueRevision revision;

  ResultProposal? _proposal;
  bool _acting = false;
  AppError? _actionError;

  /// The pending proposal, or null when none is pending (or not loaded yet).
  ResultProposal? get proposal => _proposal;

  /// The error of the last failed approve or reject, or null. The proposal stays on screen.
  AppError? get actionError => _actionError;

  /// True while an approve or reject is in flight.
  bool get isActing => _acting;

  /// First read, or the retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(() async {
    final result = await _matches.proposalFor(matchId);
    switch (result) {
      case Ok<ResultProposal?>(:final value):
        _proposal = value;
        return const Ok<void>(null);
      case Err<ResultProposal?>(:final error):
        _proposal = null;
        return Err<void>(error);
    }
  });

  /// Approves the pending result. Ok bumps [revision] and clears the proposal.
  Future<Result<void>> approve() =>
      _act(() => _matches.approveProposal(matchId), onOk: revision.bump);

  /// Rejects the pending result with an optional [reason] (blank means none). Ok clears the proposal.
  Future<Result<void>> reject({String? reason}) {
    final trimmed = reason?.trim();
    return _act(
      () => _matches.rejectProposal(
        matchId,
        reason: trimmed == null || trimmed.isEmpty ? null : trimmed,
      ),
    );
  }

  Future<Result<void>> _act(
    Future<Result<void>> Function() call, {
    void Function()? onOk,
  }) async {
    if (_acting) return const Err(Conflict(ConflictKind.businessRuleViolation));
    _acting = true;
    _actionError = null;
    notifyListeners();
    final result = await call();
    _acting = false;
    switch (result) {
      case Ok<void>():
        _proposal = null;
        onOk?.call();
      case Err<void>(:final error):
        _actionError = error;
    }
    notifyListeners();
    return result;
  }
}
