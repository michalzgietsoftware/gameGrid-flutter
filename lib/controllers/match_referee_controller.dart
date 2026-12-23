import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/match_referee.dart';
import '../models/referee_candidate.dart';
import '../services/favourite_referee_service.dart';
import '../services/match_referee_service.dart';
import 'base_controller.dart';

/// Referee assignments of one league (S64): the schedule's avatars and the owner's picker.
///
/// [load] reads the assignments of the league (any member may read them) and is the retry. [assign],
/// [unassign] change one match and, on success, reload the assignments silently. A second change for the
/// same match while one is in flight returns `Conflict(businessRuleViolation)` without a call.
///
/// The picker (owner and admin only, the page decides) reads favourites and search results through
/// [searchReferees] and stars through [toggleFavourite]. Under 3 typed characters there is no search call:
/// the favourites shown are the ones of the last call. The database decides every rule.
class MatchRefereeController extends ChangeNotifier with LoadableController {
  MatchRefereeController(this.leagueId, this._referees, this._favourites);

  final String leagueId;
  final MatchRefereeService _referees;
  final FavouriteRefereeService _favourites;

  final Map<String, MatchReferee> _byMatch = <String, MatchReferee>{};
  final Set<String> _busyMatchIds = <String>{};
  AppError? _refreshError;

  List<RefereeCandidate> _favouriteList = const <RefereeCandidate>[];
  List<RefereeCandidate> _candidates = const <RefereeCandidate>[];
  String _query = '';
  bool _searching = false;
  AppError? _pickerError;
  int _searchId = 0;

  /// The assignment shown for [matchId]: the active one, else the last inactive one, or null (none).
  MatchReferee? refereeFor(String matchId) => _byMatch[matchId];

  /// The error of the last background reload after a change, or null. The list stays.
  AppError? get refreshError => _refreshError;

  /// True while an assign or unassign of [matchId] is in flight.
  bool isBusy(String matchId) => _busyMatchIds.contains(matchId);

  /// Favourites of the league (the server's order), with the star set.
  List<RefereeCandidate> get favourites => List.unmodifiable(_favouriteList);

  /// Search results that are not favourites.
  List<RefereeCandidate> get candidates => List.unmodifiable(_candidates);

  /// The last typed query, trimmed.
  String get query => _query;

  /// True while a picker search is in flight.
  bool get searching => _searching;

  /// The error of the last picker call, or null. The lists stay.
  AppError? get pickerError => _pickerError;

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Gives the slot of [matchId] to [userId] (pending). Ok reloads the assignments.
  Future<Result<void>> assign(String matchId, String userId) async {
    if (!_startBusy(matchId)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    final result = await _referees.assign(matchId, userId);
    _busyMatchIds.remove(matchId);
    if (result is Err<MatchReferee>) {
      notifyListeners();
      return Err(result.error);
    }
    await _reload();
    return const Ok<void>(null);
  }

  /// Frees the slot of [matchId]. Ok reloads the assignments.
  Future<Result<void>> unassign(String matchId) async {
    if (!_startBusy(matchId)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    final result = await _referees.unassign(matchId);
    _busyMatchIds.remove(matchId);
    if (result is Err<void>) {
      notifyListeners();
      return Err(result.error);
    }
    await _reload();
    return const Ok<void>(null);
  }

  /// Picker search. A trimmed [text] of 3 or more characters searches by name or exact e-mail; an empty
  /// text reads the favourites only; 1 or 2 characters make no call and keep the favourites.
  Future<void> searchReferees(String text) async {
    final query = text.trim();
    _query = query;
    if (query.isNotEmpty && query.length < 3) {
      // An answer still in flight belongs to an older query: drop it.
      _searchId++;
      _searching = false;
      _candidates = const <RefereeCandidate>[];
      _pickerError = null;
      notifyListeners();
      return;
    }
    final id = ++_searchId;
    _searching = true;
    notifyListeners();
    final result = await _favourites.search(leagueId, query: query);
    if (id != _searchId) return;
    _searching = false;
    switch (result) {
      case Ok<List<RefereeCandidate>>(:final value):
        _favouriteList = [
          for (final c in value)
            if (c.isFavourite) c,
        ];
        // An empty query is the favourites only (the search has nothing else to return).
        _candidates = [
          for (final c in value)
            if (!c.isFavourite && query.isNotEmpty) c,
        ];
        _pickerError = null;
      case Err<List<RefereeCandidate>>(:final error):
        _pickerError = error;
    }
    notifyListeners();
  }

  /// Stars or unstars [candidate] (the favourite list of the league). A failed call keeps the lists and
  /// sets [pickerError]. On success an added favourite leaves the results; a removed one is searched
  /// again when the typed query is 3 or more characters, so it reappears if it matches.
  Future<Result<void>> toggleFavourite(RefereeCandidate candidate) async {
    final adding = !candidate.isFavourite;
    final result = adding
        ? await _favourites.add(leagueId, candidate.userId)
        : await _favourites.remove(leagueId, candidate.userId);
    if (result is Err<void>) {
      _pickerError = result.error;
      notifyListeners();
      return result;
    }
    _pickerError = null;
    _favouriteList = [
      for (final c in _favouriteList)
        if (c.userId != candidate.userId) c,
    ];
    if (adding) {
      _favouriteList = [
        ..._favouriteList,
        RefereeCandidate(
          userId: candidate.userId,
          displayName: candidate.displayName,
          avatarUrl: candidate.avatarUrl,
          isFavourite: true,
        ),
      ];
      _candidates = [
        for (final c in _candidates)
          if (c.userId != candidate.userId) c,
      ];
      notifyListeners();
    } else if (_query.length >= 3) {
      await searchReferees(_query);
    } else {
      notifyListeners();
    }
    return const Ok<void>(null);
  }

  bool _startBusy(String matchId) {
    if (_busyMatchIds.contains(matchId)) return false;
    _busyMatchIds.add(matchId);
    notifyListeners();
    return true;
  }

  Future<Result<void>> _fetch() async {
    final result = await _referees.listForLeague(leagueId);
    switch (result) {
      case Ok<List<MatchReferee>>(:final value):
        _replace(value);
        return const Ok<void>(null);
      case Err<List<MatchReferee>>(:final error):
        return Err(error);
    }
  }

  /// Silent reload after a change: the list stays on screen, a failure sets [refreshError].
  Future<void> _reload() async {
    final result = await _referees.listForLeague(leagueId);
    switch (result) {
      case Ok<List<MatchReferee>>(:final value):
        _refreshError = null;
        _replace(value);
      case Err<List<MatchReferee>>(:final error):
        _refreshError = error;
        notifyListeners();
    }
  }

  void _replace(List<MatchReferee> rows) {
    _byMatch
      ..clear()
      ..addEntries(rows.map((r) => MapEntry(r.matchId, r)));
    notifyListeners();
  }
}
