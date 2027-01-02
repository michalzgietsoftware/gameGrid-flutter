import 'package:flutter/foundation.dart';

import '../domain/result.dart';
import '../domain/standings/compute_standings.dart';
import '../domain/standings/sort_standings.dart';
import '../domain/standings/standing_row.dart';
import '../models/match.dart';
import '../models/team.dart';
import '../services/match_service.dart';
import '../services/team_service.dart';
import 'base_controller.dart';

/// One line of the table with its position: [rank] is 1-based and unique (no shared ranks), the
/// order of the table is the order of the list.
class RankedStanding {
  const RankedStanding({required this.rank, required this.row});

  final int rank;
  final StandingRow row;
}

/// Standings of one league (S39): teams and FINISHED matches are fetched in parallel, then
/// computed and sorted by the S38 domain functions.
///
/// [load] is the first fetch and the retry after an error; it shows [ViewState.loading]. A failure of
/// either fetch is the error state and keeps the previous data. [refresh] is a silent reload (S41):
/// no loading state, the rows stay on screen when it fails, and it does nothing while a load is in
/// flight. Only the newest load or the newest successful refresh may commit its data.
///
/// [skippedMatches] counts FINISHED matches whose final score is not legal (S38 `onInvalid`); the UI
/// can show a notice for them. They add nothing to the table.
class StandingsController extends ChangeNotifier with LoadableController {
  StandingsController(
    this._teams,
    this._matches,
    this.leagueId, {
    this.isTournament = false,
  });

  final TeamService _teams;
  final MatchService _matches;
  final String leagueId;

  /// True for a league of a tournament format: it keeps every match, like the `league_standings`
  /// view. A league of format `league` counts only matches without a stage (S157). No caller sets
  /// this yet; the tournament pages (S155) will.
  final bool isTournament;

  List<RankedStanding> _rows = const [];
  int _skippedMatches = 0;

  /// Counts the load calls; only the newest load may commit its data.
  int _loadToken = 0;

  /// Counts the refresh calls; only the newest refresh may commit its data.
  int _refreshSeq = 0;

  /// The table in rank order. Empty before the first successful load and for a league without teams.
  List<RankedStanding> get rows => List.unmodifiable(_rows);

  /// True when there are no rows: for a league without teams, and also before the first successful
  /// load. A screen must check [state] first to tell loading and error from an empty league.
  bool get isEmpty => _rows.isEmpty;

  /// FINISHED matches of the last successful fetch that were skipped for an illegal final score.
  int get skippedMatches => _skippedMatches;

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() {
    final token = ++_loadToken;
    return run(() => _fetch(token));
  }

  /// Silent reload after a change made elsewhere (a saved result): no loading state, keeps the rows
  /// on screen, and keeps them when the fetch fails. It does nothing while a load is in flight.
  ///
  /// A success moves the state to ready (so a screen leaves the error state). Of overlapping refreshes
  /// only the newest one commits; a refresh is also discarded when a load started after it.
  Future<void> refresh() async {
    if (state == ViewState.loading) return;
    final loadAtStart = _loadToken;
    final seq = ++_refreshSeq;
    final result = await _compute();
    if (seq != _refreshSeq || loadAtStart != _loadToken) return;
    if (result case Ok<_Computed>(:final value)) {
      _commit(value);
      await run(_succeeded, showLoading: false);
    }
  }

  Future<Result<void>> _succeeded() async => const Ok<void>(null);

  Future<Result<void>> _fetch(int token) async {
    final result = await _compute();
    return switch (result) {
      Ok<_Computed>(:final value) => _apply(token, value),
      Err<_Computed>(:final error) => Err<void>(error),
    };
  }

  /// Commits the data only for the newest load call. A stale call returns Ok without changing the
  /// data; [LoadableController.run] already ignores its state change.
  Result<void> _apply(int token, _Computed value) {
    if (token == _loadToken) _commit(value);
    return const Ok<void>(null);
  }

  void _commit(_Computed value) {
    _rows = value.rows;
    _skippedMatches = value.skipped;
  }

  /// Fetches the teams and the FINISHED matches in parallel and computes the table. The teams error
  /// wins when both fail.
  Future<Result<_Computed>> _compute() async {
    final teamsCall = _teams.list(leagueId);
    final matchesCall = _matches.listByLeague(
      leagueId,
      status: MatchStatus.finished,
    );
    final teamsResult = await teamsCall;
    final matchesResult = await matchesCall;

    if (teamsResult case Err<List<Team>>(:final error)) return Err(error);
    if (matchesResult case Err<List<Match>>(:final error)) return Err(error);
    final teams = (teamsResult as Ok<List<Team>>).value;
    // Same rule as the league_standings view: in a league the table is the regular season, so
    // playoff matches (with a stage) do not count; a tournament league keeps every match (S157).
    final matches = [
      for (final m in (matchesResult as Ok<List<Match>>).value)
        if (isTournament || m.stageId == null) m,
    ];

    var skipped = 0;
    final computed = computeStandings(
      teams,
      matches,
      onInvalid: (_) => skipped++,
    );
    final sorted = sortStandings(computed);
    final ranked = [
      for (var i = 0; i < sorted.length; i++)
        RankedStanding(rank: i + 1, row: sorted[i]),
    ];
    return Ok(_Computed(ranked, skipped));
  }
}

/// The table and the skipped-match count of one successful fetch. Private to this file.
class _Computed {
  const _Computed(this.rows, this.skipped);

  final List<RankedStanding> rows;
  final int skipped;
}
