import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/match_visibility.dart' as visibility;
import '../domain/result.dart';
import '../models/match_detail.dart';
import '../services/match_service.dart';
import 'base_controller.dart';

/// Public match page (S43, `/matches/:matchId`): one match with its teams and league (S42 getDetail).
///
/// [load] is the first fetch and the retry; it shows [ViewState.loading]. NotFound (an unknown id, or
/// a private league for a viewer who is not its owner) and other errors are kept in [error] and clear
/// the detail; the page decides the text. [isOwner] is read at call time from the loaded league and
/// [currentUserId], so a sign-in or sign-out after the load is seen without a reload.
class MatchDetailController extends ChangeNotifier with LoadableController {
  MatchDetailController(
    this._matches,
    this.matchId, {
    required this.currentUserId,
  });

  final MatchService _matches;
  final String matchId;

  /// The signed-in user's id, or null for a signed-out visitor. Read on each [isOwner] call.
  final String? Function() currentUserId;

  MatchDetail? _detail;

  /// The loaded match and league, or null while loading or after a failed fetch.
  MatchDetail? get detail => _detail;

  /// True when the last fetch found no visible match (the page shows the 404 page).
  bool get isNotFound => state == ViewState.error && error is NotFound;

  /// True when the signed-in viewer owns the league of the loaded match. False while nothing is
  /// loaded and for a signed-out visitor.
  bool get isOwner {
    final loaded = _detail;
    return loaded != null && visibility.isOwner(loaded.league, currentUserId());
  }

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Silent reload (S86 live polling): no loading state, and a failed reload keeps the loaded detail and
  /// the ready state, so a network blip never replaces the page with an error.
  Future<void> refresh() async {
    final result = await _matches.getDetail(matchId);
    if (result case Ok<MatchDetail>(:final value)) {
      _detail = value;
      notifyListeners();
    }
  }

  Future<Result<void>> _fetch() async {
    final result = await _matches.getDetail(matchId);
    switch (result) {
      case Ok<MatchDetail>(:final value):
        _detail = value;
        return const Ok<void>(null);
      case Err<MatchDetail>(:final error):
        _detail = null;
        return Err<void>(error);
    }
  }
}
