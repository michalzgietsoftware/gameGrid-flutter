import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/consent_texts.dart';
import '../domain/result.dart';
import '../services/team_roster_service.dart';

/// Invitee side of a statistician link (S109, `/staff/claim`): the signed-in user reads the team of the token
/// with [peek], then accepts it with [accept].
///
/// [peek] runs once after sign-in and sets [team], the name the declaration shows ("I am the statistician of
/// {team}"). It does not claim the token. An invalid or expired token, or the rate limit, sets [error]; an
/// invalid token also spends it ([tokenSpent]), and the page drops it. [accept] needs the declaration checkbox
/// ([declarationAccepted]); without it nothing is sent. On success [teamName] is set. A failure other than an
/// invalid token keeps the token, so the invitee can retry. A second accept after success does nothing.
class AcceptStaffLinkController extends ChangeNotifier {
  AcceptStaffLinkController(this.token, this._roster);

  /// The raw token from the link fragment. Never logged, never shown.
  final String token;

  final TeamRosterService _roster;
  String? _team;
  String? _teamName;
  AppError? _error;
  bool _peeking = false;
  bool _accepting = false;
  bool _tokenSpent = false;
  bool _disposed = false;

  /// The team the declaration names, once [peek] succeeded, or null.
  String? get team => _team;

  /// The team of the linked entry once accepted, or null.
  String? get teamName => _teamName;

  /// The failure of the last peek or accept, or null.
  AppError? get error => _error;

  /// True while the preview call is in flight.
  bool get peeking => _peeking;

  /// True while the claim call is in flight.
  bool get accepting => _accepting;

  /// True when the token can no longer be used (accepted, or refused as invalid). The page forgets it.
  bool get tokenSpent => _tokenSpent;

  /// Reads the team of the token (`peek_staff_link`). Runs once; it claims nothing.
  Future<void> peek() async {
    if (_peeking || _team != null || _teamName != null || _tokenSpent) return;
    _peeking = true;
    _error = null;
    _notify();
    final result = await _roster.peekStaffLink(token);
    _peeking = false;
    switch (result) {
      case Ok<String>(:final value):
        _team = value;
      case Err<String>(:final error):
        _error = error;
        _tokenSpent =
            error is Conflict && error.kind == ConflictKind.claimInvalid;
    }
    _notify();
  }

  /// Claims the link for the signed-in user.
  Future<Result<String>> accept({required bool declarationAccepted}) async {
    final done = _teamName;
    if (done != null) return Ok(done);
    if (_accepting || _tokenSpent) {
      return const Err(Conflict(ConflictKind.claimInvalid));
    }
    if (!declarationAccepted) {
      const error = Validation({'declaration': 'required'}, null);
      _error = error;
      _notify();
      return const Err(error);
    }
    _accepting = true;
    _error = null;
    _notify();
    final result = await _roster.claimStaffLink(
      token,
      StatisticianDeclaration.version,
    );
    _accepting = false;
    switch (result) {
      case Ok<String>(:final value):
        _teamName = value;
        _tokenSpent = true;
      case Err<String>(:final error):
        _error = error;
        _tokenSpent =
            error is Conflict && error.kind == ConflictKind.claimInvalid;
    }
    _notify();
    return result;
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
