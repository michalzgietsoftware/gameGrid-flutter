import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/league.dart';
import '../services/league_service.dart';
import 'base_controller.dart';

/// League page (S21): the signed-in owner's league, loaded by id.
///
/// [load] is the first fetch and the retry after an error; it shows [ViewState.loading]. [reload]
/// refreshes in the background: the league stays on screen until the new one arrives. A failed fetch
/// (including NotFound, which is also what other users' leagues give) clears [league] and keeps the
/// [error], so the page shows the error view. The page decides the text; NotFound never says whether
/// the league exists.
class LeagueDetailController extends ChangeNotifier with LoadableController {
  LeagueDetailController(this._leagues, this.leagueId);

  final LeagueService _leagues;
  final String leagueId;

  League? _league;

  /// The loaded league, or null while loading or after a failed fetch.
  League? get league => _league;

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Background refresh. Does not enter [ViewState.loading]; see the class comment.
  Future<void> reload() => run(_fetch, showLoading: false);

  Future<Result<void>> _fetch() async {
    final result = await _leagues.getMine(leagueId);
    return switch (result) {
      Ok<League>(:final value) => _apply(value),
      Err<League>(:final error) => _fail(error),
    };
  }

  Result<void> _apply(League value) {
    _league = value;
    return const Ok<void>(null);
  }

  Result<void> _fail(AppError error) {
    _league = null;
    return Err<void>(error);
  }
}
