import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter/foundation.dart';

import '../domain/result.dart';
import '../models/match.dart';
import '../services/match_service.dart';
import 'base_controller.dart';

/// Schedule tab (S33): the matches of one league and the date-range filter.
///
/// [load] is the first fetch and the retry after an error; it shows [ViewState.loading]. A reload
/// resets the filter to [fullRange], because the schedule may have changed (S32 regenerates it).
///
/// Dates are local calendar days: [fullRange] runs from the first match's day to the day after the
/// last one, and a match is visible when its local day lies in [filter], both ends included. Both
/// ranges are null when there are no matches.
class ScheduleListController extends ChangeNotifier with LoadableController {
  ScheduleListController(this._service, this.leagueId);

  final MatchService _service;
  final String leagueId;

  List<Match> _matches = const [];

  /// Matches with a referee result awaiting the owner's decision (S107). Empty for anyone who is not
  /// owner or admin.
  Set<String> _awaiting = const <String>{};

  /// The ids of the matches with a pending referee result (S107, the Awaiting approval badge).
  Set<String> get awaitingApproval => Set.unmodifiable(_awaiting);

  /// The range the user chose, or null for the default [fullRange].
  DateTimeRange? _chosenFilter;

  /// Every match of the last successful fetch, ordered by kick-off time.
  List<Match> get all => List.unmodifiable(_matches);

  /// From the first match's local day to the day after the last match's local day, or null when
  /// there are no matches.
  DateTimeRange? get fullRange {
    if (_matches.isEmpty) return null;
    final days = [for (final m in _matches) _dayOf(m.scheduledAt.toLocal())]
      ..sort();
    final last = days.last;
    return DateTimeRange(
      start: days.first,
      end: DateTime(last.year, last.month, last.day + 1),
    );
  }

  /// The active date range: the chosen one, else [fullRange]. Null when there are no matches.
  DateTimeRange? get filter => _chosenFilter ?? fullRange;

  /// The matches whose local day lies in [filter], in kick-off order.
  List<Match> get visible {
    final range = filter;
    if (range == null) return const [];
    return [
      for (final m in _matches)
        if (_inRange(_dayOf(m.scheduledAt.toLocal()), range)) m,
    ];
  }

  /// Counts the load calls; only the newest one may commit its result.
  int _loadToken = 0;

  /// First fetch, or retry after an error. Shows [ViewState.loading]. Overlapping calls are fine: an
  /// older call that answers after a newer one has started does not replace the newer data.
  Future<void> load() {
    final token = ++_loadToken;
    return run(() => _fetch(token));
  }

  /// Drops the chosen range, so [filter] is [fullRange] again. The page calls it after a schedule
  /// was generated: the old range may not match the new matches (S41).
  void clearFilter() {
    if (_chosenFilter == null) return;
    _chosenFilter = null;
    notifyListeners();
  }

  /// Sets the date range. Only the local days of [range] matter; the times are ignored.
  void setFilter(DateTimeRange range) {
    _chosenFilter = DateTimeRange(
      start: _dayOf(range.start),
      end: _dayOf(range.end),
    );
    notifyListeners();
  }

  /// Silent reload after a change made elsewhere (a saved result, S36): no loading state, keeps the
  /// filter and the list on screen, and keeps the list when the fetch fails. It does nothing while a
  /// load is in flight. The token moves only when the refresh succeeds, and a load that started
  /// meanwhile wins over the refreshed data.
  Future<void> refresh() async {
    if (state == ViewState.loading) return;
    final started = _loadToken;
    final result = await _readAll();
    if (started != _loadToken) return;
    if (result case Ok<(List<Match>, Set<String>)>(:final value)) {
      _loadToken++;
      _matches = value.$1;
      _awaiting = value.$2;
      notifyListeners();
    }
  }

  Future<Result<void>> _fetch(int token) async {
    final result = await _readAll();
    return switch (result) {
      Ok<(List<Match>, Set<String>)>(:final value) => _apply(token, value),
      Err<(List<Match>, Set<String>)>(:final error) => Err<void>(error),
    };
  }

  /// The matches and the pending-result ids of the league. Either read failing fails the load.
  Future<Result<(List<Match>, Set<String>)>> _readAll() async {
    final matches = await _service.listByLeague(leagueId);
    if (matches case Err<List<Match>>(:final error)) {
      return Err(error);
    }
    final pending = await _service.pendingProposalMatchIds(leagueId);
    if (pending case Err<Set<String>>(:final error)) {
      return Err(error);
    }
    return Ok((
      (matches as Ok<List<Match>>).value,
      (pending as Ok<Set<String>>).value,
    ));
  }

  /// Commits the list only for the newest load call. A stale call returns Ok without changing the
  /// data; [LoadableController.run] already ignores its state change.
  Result<void> _apply(int token, (List<Match>, Set<String>) value) {
    if (token == _loadToken) {
      _matches = value.$1;
      _awaiting = value.$2;
      _chosenFilter = null;
    }
    return const Ok<void>(null);
  }
}

DateTime _dayOf(DateTime local) => DateTime(local.year, local.month, local.day);

bool _inRange(DateTime day, DateTimeRange range) =>
    !day.isBefore(_dayOf(range.start)) && !day.isAfter(_dayOf(range.end));
