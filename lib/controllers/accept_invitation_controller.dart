import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../services/invitation_accept_service.dart';

/// The refusals of `accept_league_invitation` the result screen explains (S62). Pages map each to text.
enum InvitationOutcome {
  invalid,
  revoked,
  alreadyAccepted,
  expired,
  emailMismatch,
}

/// State of the accept page (S62). The token is held only until the call ends, so it never reaches a
/// result screen; after a network or unknown failure it is kept so that Retry can send it again.
///
/// Pages call [accept] once after the first frame. A success sets [acceptedLeagueId] and the page
/// opens the league; a refusal sets [outcome]; any other failure sets [error].
class AcceptInvitationController extends ChangeNotifier {
  /// [token] is the raw token of the link, or null when the page has none (the result route).
  /// [initialOutcome] is a result handed over by the page that already ran the call.
  AcceptInvitationController(
    this._service, {
    String? token,
    InvitationOutcome? initialOutcome,
  }) : _token = token,
       _outcome =
           initialOutcome ?? (token == null ? InvitationOutcome.invalid : null);

  final InvitationAcceptService _service;
  String? _token;
  InvitationOutcome? _outcome;
  AppError? _error;
  String? _acceptedLeagueId;
  bool _accepting = false;
  bool _disposed = false;

  /// The refusal of the link, or null while waiting, after success and after other failures.
  InvitationOutcome? get outcome => _outcome;

  /// The failure that is not a refusal of the link (network, unknown, signed out), or null.
  AppError? get error => _error;

  /// The league the caller joined, set once after success.
  String? get acceptedLeagueId => _acceptedLeagueId;

  bool get isAccepting => _accepting;

  /// True while the call is still to be made or retried (a token is held and nothing decided yet).
  bool get canAccept =>
      _token != null && _outcome == null && _acceptedLeagueId == null;

  /// Sends the token once. A call while one is in flight, or after a decided result, does nothing.
  Future<void> accept() async {
    final token = _token;
    if (_accepting ||
        token == null ||
        _outcome != null ||
        _acceptedLeagueId != null) {
      return;
    }
    _accepting = true;
    _error = null;
    _notify();
    final result = await _service.accept(token);
    _accepting = false;
    switch (result) {
      case Ok(:final value):
        _token = null;
        _acceptedLeagueId = value.leagueId;
      case Err(:final error):
        _applyError(error);
    }
    _notify();
  }

  void _applyError(AppError error) {
    final outcome = switch (error) {
      Conflict(kind: ConflictKind.invitationInvalid) =>
        InvitationOutcome.invalid,
      Conflict(kind: ConflictKind.invitationRevoked) =>
        InvitationOutcome.revoked,
      Conflict(kind: ConflictKind.invitationAlreadyAccepted) =>
        InvitationOutcome.alreadyAccepted,
      Conflict(kind: ConflictKind.invitationExpired) =>
        InvitationOutcome.expired,
      Conflict(kind: ConflictKind.invitationEmailMismatch) =>
        InvitationOutcome.emailMismatch,
      _ => null,
    };
    if (outcome != null) {
      _token = null;
      _outcome = outcome;
      _error = null;
    } else {
      _error = error;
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
