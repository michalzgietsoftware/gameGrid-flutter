import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/league.dart';
import '../services/league_service.dart';
import 'base_controller.dart';
import 'connectivity_controller.dart';

/// League page (S21): the signed-in owner's league, loaded by id.
///
/// [load] is the first fetch and the retry after an error; it shows [ViewState.loading]. A failed
/// load (including NotFound, which is also what other users' leagues give) clears [league] and keeps
/// the [error], so the page shows the error view. The page decides the text; NotFound never says
/// whether the league exists.
///
/// [reload] refreshes in the background: the league stays on screen until the new one arrives. When
/// a league is already loaded, a failed reload keeps it and the ready state; the error is kept in
/// [refreshError] (other errors) and the page stays as it is. NotFound still clears the league and
/// sets the error state, because the league is gone. Without a loaded league a reload behaves as a
/// load.
class LeagueDetailController extends ChangeNotifier with LoadableController {
  /// With [connectivity], the league reloads silently when the connection comes back (S52).
  LeagueDetailController(
    this._leagues,
    this.leagueId, {
    ConnectivityController? connectivity,
  }) {
    _connectivity = connectivity;
    _connectivity?.addReconnectListener(_onReconnect);
  }

  final LeagueService _leagues;
  final String leagueId;
  ConnectivityController? _connectivity;

  League? _league;
  AppError? _refreshError;

  /// The loaded league, or null while loading or after a failed fetch.
  League? get league => _league;

  /// The error of the last background reload that failed while a league was loaded, or null.
  /// Cleared by the next successful fetch. The league stays on screen while this is set.
  AppError? get refreshError => _refreshError;

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Background refresh. Does not enter [ViewState.loading]; see the class comment.
  Future<void> reload() => run(_reloadFetch, showLoading: false);

  /// Replaces the loaded league with [value] (S87: the league's visibility changed) without a loading
  /// state. No effect when no league is loaded.
  void replaceLeague(League value) {
    if (_league == null) return;
    _league = value;
    notifyListeners();
  }

  /// Reconnect: a silent reload (a load when nothing is loaded yet, see [reload]).
  void _onReconnect() => unawaited(reload());

  @override
  void dispose() {
    _connectivity?.removeReconnectListener(_onReconnect);
    _connectivity = null;
    super.dispose();
  }

  Future<Result<void>> _fetch() async {
    final result = await _leagues.getMine(leagueId);
    return switch (result) {
      Ok<League>(:final value) => _apply(value),
      Err<League>(:final error) => _fail(error),
    };
  }

  Future<Result<void>> _reloadFetch() async {
    if (_league == null) return _fetch();
    final result = await _leagues.getMine(leagueId);
    return switch (result) {
      Ok<League>(:final value) => _apply(value),
      Err<League>(:final error) when error is NotFound => _fail(error),
      Err<League>(:final error) => _keepAfterFailedReload(error),
    };
  }

  Result<void> _apply(League value) {
    _league = value;
    _refreshError = null;
    return const Ok<void>(null);
  }

  /// A failed reload with a loaded league: the league and the ready state stay.
  Result<void> _keepAfterFailedReload(AppError error) {
    _refreshError = error;
    return const Ok<void>(null);
  }

  Result<void> _fail(AppError error) {
    _league = null;
    _refreshError = null;
    return Err<void>(error);
  }
}
