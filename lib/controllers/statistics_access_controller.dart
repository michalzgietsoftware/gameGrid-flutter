import 'package:flutter/foundation.dart';

import '../domain/result.dart';
import '../models/statistics_grant.dart';
import '../services/statistics_access_service.dart';
import 'base_controller.dart';

/// The "Statistics access" section of the team editor (S112): who reads the team's statistics.
///
/// [load] reads the grants, the implicit readers (managers and statisticians) and the team's matches (the
/// labels of the one-match grants and the scope choice); it is the retry of [ViewState.error]. [canManage]
/// is true for the team owner and the team's statisticians: they see the add and remove controls. It is
/// read from the implicit readers, where the caller's own row carries their role (`owner` or
/// `statistician`), so no second call is made. The server checks every write anyway.
///
/// [add] grants access by e-mail (trimmed) and [remove] revokes a grant; both change the list only on
/// success. A user with two roles is listed once ([implicitReaders]).
class StatisticsAccessController extends ChangeNotifier
    with LoadableController {
  StatisticsAccessController(
    this.teamProfileId,
    this._access, {
    this.currentUserId,
  });

  final String teamProfileId;
  final StatisticsAccessService _access;

  /// The signed-in user's id, or null when signed out (then [canManage] is false).
  final String? currentUserId;

  List<StatisticsGrant> _grants = const [];
  List<ImplicitStatisticsReader> _readers = const [];
  List<StatisticsMatch> _matches = const [];

  /// The grants, in the order the database returns them, with the match labels filled in.
  List<StatisticsGrant> get grants => List.unmodifiable(_grants);

  /// The managers and statisticians, one row per user (the first of their roles).
  List<ImplicitStatisticsReader> get implicitReaders {
    final seen = <String>{};
    return [
      for (final reader in _readers)
        if (seen.add(reader.userId)) reader,
    ];
  }

  /// The team's matches (every status) for the one-match scope and the labels.
  List<StatisticsMatch> get matches => List.unmodifiable(_matches);

  /// True for the owner and the statisticians of the team: the add and remove controls show.
  bool get canManage {
    final me = currentUserId;
    if (me == null) return false;
    return _readers.any(
      (r) =>
          r.userId == me &&
          (r.viaRole == 'owner' || r.viaRole == 'statistician'),
    );
  }

  /// First read, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(() async {
    final grants = await _access.list(teamProfileId);
    if (grants case Err<List<StatisticsGrant>>(:final error)) {
      return Err<void>(error);
    }
    final readers = await _access.listImplicit(teamProfileId);
    if (readers case Err<List<ImplicitStatisticsReader>>(:final error)) {
      return Err<void>(error);
    }
    final matches = await _access.listMatches(teamProfileId);
    if (matches case Err<List<StatisticsMatch>>(:final error)) {
      return Err<void>(error);
    }
    _matches = (matches as Ok<List<StatisticsMatch>>).value;
    _readers = (readers as Ok<List<ImplicitStatisticsReader>>).value;
    _grants = [
      for (final grant in (grants as Ok<List<StatisticsGrant>>).value)
        grant.withMatchLabel(_labelOf(grant.matchId)),
    ];
    return const Ok<void>(null);
  });

  /// Grants read access to the registered user with [email]. [matchId] null means every match. Returns
  /// the service result; the list gains the grant on success.
  Future<Result<void>> add({required String email, String? matchId}) async {
    final result = await _access.grant(
      teamProfileId,
      email: email.trim(),
      matchId: matchId,
    );
    switch (result) {
      case Err<StatisticsGrant>(:final error):
        return Err<void>(error);
      case Ok<StatisticsGrant>(:final value):
        _grants = [..._grants, value.withMatchLabel(_labelOf(value.matchId))];
        notifyListeners();
        return const Ok<void>(null);
    }
  }

  /// Removes the grant [grantId]. Returns the service result; the row leaves the list on success.
  Future<Result<void>> remove(String grantId) async {
    final result = await _access.revoke(grantId);
    if (result is Ok<void>) {
      _grants = [
        for (final grant in _grants)
          if (grant.id != grantId) grant,
      ];
      notifyListeners();
    }
    return result;
  }

  String? _labelOf(String? matchId) {
    if (matchId == null) return null;
    for (final match in _matches) {
      if (match.id == matchId) return match.label;
    }
    return null;
  }
}
