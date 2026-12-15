import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/league_invitation.dart';
import '../models/league_member.dart';
import '../services/invitation_service.dart';
import 'base_controller.dart';

/// Pending invitations of one league (S61): the list, invite by e-mail and revoke. The page creates it
/// only for a caller who may manage members (`LeagueRules.canManageMembersAsRole`).
///
/// [load] reads the pending list and is the retry; it shows [ViewState.loading]. [invite] and [revoke]
/// call the service and, on success, reload the list silently. A failed reload after a successful change
/// keeps the list and sets [refreshError]. A second revoke of the same invitation, or a second invite
/// while one is in flight, returns `Conflict(businessRuleViolation)` without a call.
class InvitationsController extends ChangeNotifier with LoadableController {
  InvitationsController(this._service, this.leagueId);

  final InvitationService _service;
  final String leagueId;

  List<LeagueInvitation> _invitations = const <LeagueInvitation>[];
  AppError? _refreshError;
  bool _inviting = false;
  final Set<String> _busyIds = <String>{};

  /// The pending invitations, newest first. Unmodifiable.
  List<LeagueInvitation> get invitations => List.unmodifiable(_invitations);

  /// True while the first load or a retry is in flight.
  bool get loading => state == ViewState.loading;

  /// The error of the last background reload that failed after a change, or null. The list stays.
  AppError? get refreshError => _refreshError;

  /// True while an invite call is in flight.
  bool get isInviting => _inviting;

  /// True while a revoke of [invitationId] is in flight.
  bool isBusy(String invitationId) => _busyIds.contains(invitationId);

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Invites [email] as [role] (admin or viewer; the owner is never offered). The address is trimmed
  /// here as well. Ok reloads the list.
  Future<Result<void>> invite(String email, LeagueRole role) async {
    if (_inviting) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    _inviting = true;
    notifyListeners();
    final result = await _service.invite(leagueId, email.trim(), role);
    _inviting = false;
    if (result is Ok<void>) {
      await _reload();
    } else {
      notifyListeners();
    }
    return result;
  }

  /// Revokes the pending invitation [invitationId]. Ok reloads the list.
  Future<Result<void>> revoke(String invitationId) async {
    if (!_busyIds.add(invitationId)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    notifyListeners();
    final result = await _service.revoke(invitationId);
    _busyIds.remove(invitationId);
    if (result is Ok<void>) {
      await _reload();
    } else {
      notifyListeners();
    }
    return result;
  }

  Future<Result<void>> _fetch() async {
    final result = await _service.listPending(leagueId);
    return switch (result) {
      Ok<List<LeagueInvitation>>(:final value) => _apply(value),
      Err<List<LeagueInvitation>>(:final error) => Err<void>(error),
    };
  }

  Result<void> _apply(List<LeagueInvitation> value) {
    _invitations = value;
    _refreshError = null;
    return const Ok<void>(null);
  }

  /// Silent reload after a change. Keeps the list on failure and records the error.
  Future<void> _reload() async {
    final result = await _service.listPending(leagueId);
    switch (result) {
      case Ok<List<LeagueInvitation>>(:final value):
        _apply(value);
      case Err<List<LeagueInvitation>>(:final error):
        _refreshError = error;
    }
    notifyListeners();
  }
}
