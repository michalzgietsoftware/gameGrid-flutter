import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/result.dart';
import '../models/team_profile_suggestion.dart';
import '../services/team_link_service.dart';

/// Type-ahead search of team profiles for the league add-team dialog (S98).
///
/// [onQueryChanged] is called on every keystroke. Fewer than [minLength] trimmed characters clear the
/// suggestions and cancel the pending search, with no service call. Otherwise one search runs after
/// [debounce] without a new keystroke, for at most [limit] suggestions. Only the response to the latest
/// query is applied: an older response is dropped, also one that arrives after a newer one or after a
/// clear. A failed search clears the list without an error state (manual entry stays possible).
/// [clear] drops the list (the dialog calls it after a pick). No notify after [dispose].
class TeamSearchController extends ChangeNotifier {
  TeamSearchController(
    this._links, {
    this.debounce = const Duration(milliseconds: 300),
  });

  /// Fewer trimmed characters than this are not searched (the database returns nothing for them too).
  static const int minLength = 3;

  /// Most suggestions one search asks for.
  static const int limit = 10;

  final TeamLinkService _links;

  /// Quiet time after the last keystroke before the search runs.
  final Duration debounce;

  final ValueNotifier<List<TeamProfileSuggestion>> _suggestions =
      ValueNotifier<List<TeamProfileSuggestion>>(const []);
  bool _loading = false;
  Timer? _timer;

  /// Bumped by every query change and clear: a response is applied only while its number is current.
  int _sequence = 0;
  bool _disposed = false;

  /// The suggestions of the latest answered query (empty below [minLength] or after an error).
  ValueListenable<List<TeamProfileSuggestion>> get suggestions => _suggestions;

  /// True while the latest query waits for its answer.
  bool get loading => _loading;

  /// Reports the text of the search field. Restarts the debounce timer on every call.
  void onQueryChanged(String text) {
    if (_disposed) return;
    final query = text.trim();
    _cancelPending();
    if (query.length < minLength) {
      _clearResults();
      return;
    }
    final sequence = _sequence;
    _timer = Timer(debounce, () => _search(query, sequence));
  }

  /// Drops the suggestions and any search in flight (the dialog calls it after a pick).
  void clear() {
    _cancelPending();
    _clearResults();
  }

  Future<void> _search(String query, int sequence) async {
    _timer = null;
    _loading = true;
    _notify();
    final result = await _links.search(query, limit: limit);
    if (_disposed || sequence != _sequence) return;
    _loading = false;
    switch (result) {
      case Ok<List<TeamProfileSuggestion>>(:final value):
        _suggestions.value = List.unmodifiable(value);
      case Err<List<TeamProfileSuggestion>>():
        _suggestions.value = const [];
    }
    _notify();
  }

  /// Ends the current query: its timer is cancelled and its answer will be dropped.
  void _cancelPending() {
    _timer?.cancel();
    _timer = null;
    _sequence++;
  }

  void _clearResults() {
    if (_disposed) return;
    _loading = false;
    _suggestions.value = const [];
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _suggestions.dispose();
    super.dispose();
  }
}
