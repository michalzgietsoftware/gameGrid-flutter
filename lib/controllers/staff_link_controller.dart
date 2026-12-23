import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/consent_texts.dart';
import '../domain/result.dart';
import '../models/staff_link.dart';
import '../services/team_roster_service.dart';

/// Manager side of a statistician entry in the team editor (S109): "This is me" links the manager's own
/// account, "Invite" creates a single-use link.
///
/// Each action shows [busy] while the call runs and keeps the last [error]. [createLink] keeps the new
/// [link] (the token is shown once, in the dialog) until [clearLink]. The declaration is checked here
/// before any call: [linkSelf] without it is `Err(Validation)` and sends nothing.
///
/// Not a [LoadableController]: its actions return a [ClaimLink] or a link, not a `Result<void>`.
class StaffLinkController extends ChangeNotifier {
  StaffLinkController(this._roster);

  final TeamRosterService _roster;
  bool _busy = false;
  AppError? _error;
  ClaimLink? _link;
  bool _disposed = false;

  /// True while a call is in flight.
  bool get busy => _busy;

  /// The failure of the last action, or null.
  AppError? get error => _error;

  /// The link of the last successful [createLink], or null.
  ClaimLink? get link => _link;

  /// "This is me": the manager links their own account to the entry. [declarationAccepted] is the
  /// checkbox of the dialog; without it nothing is sent.
  Future<Result<void>> linkSelf(
    String personId, {
    required bool declarationAccepted,
  }) async {
    if (!declarationAccepted) {
      return _fail(const Validation({'declaration': 'required'}, null));
    }
    return _run(
      () => _roster.linkSelf(personId, StatisticianDeclaration.version),
    );
  }

  /// "Invite to the statistician role": creates a single-use link for the entry.
  Future<Result<ClaimLink>> createLink(String personId) async {
    _busy = true;
    _error = null;
    _notify();
    final result = await _roster.createStaffLink(personId);
    _busy = false;
    switch (result) {
      case Ok<ClaimLink>(:final value):
        _link = value;
      case Err<ClaimLink>(:final error):
        _error = error;
    }
    _notify();
    return result;
  }

  /// Forgets the link shown in the dialog (the token stays only in the dialog that showed it).
  void clearLink() {
    _link = null;
    _notify();
  }

  Future<Result<void>> _run(Future<Result<void>> Function() action) async {
    _busy = true;
    _error = null;
    _notify();
    final result = await action();
    _busy = false;
    if (result case Err<void>(:final error)) _error = error;
    _notify();
    return result;
  }

  Result<void> _fail(AppError error) {
    _error = error;
    _notify();
    return Err(error);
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
