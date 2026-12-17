import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/team_link_request.dart';
import '../services/team_link_service.dart';
import 'base_controller.dart';

/// Manager inbox of the league requests on `/teams` (S98): the pending requests for the teams the
/// signed-in user manages.
///
/// [load] is the first fetch and the retry; it shows [ViewState.loading]. [respond] accepts or declines
/// one request: on success the request leaves [requests] (an accept links the entry; nothing else is
/// reloaded). A failed answer keeps the list and returns its error. One answer per request id is in
/// flight at a time; a second one returns a Conflict with no call. No notify after dispose.
class LinkRequestsController extends ChangeNotifier with LoadableController {
  LinkRequestsController(this._links);

  final TeamLinkService _links;

  List<TeamLinkRequest> _requestList = const [];

  /// Request ids with an answer in flight.
  final Set<String> _responding = {};

  /// The pending requests of the last successful load, newest first.
  List<TeamLinkRequest> get requests => List.unmodifiable(_requestList);

  /// True while an answer to the request [id] is in flight.
  bool isResponding(String id) => _responding.contains(id);

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Accepts ([accept] true) or declines [request]. Returns the server's answer. The request leaves the
  /// list only on Ok; a request that is no longer pending comes back as `Conflict(linkRequestNotPending)`.
  Future<Result<void>> respond(
    TeamLinkRequest request, {
    required bool accept,
  }) async {
    if (!_responding.add(request.id)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    notifyListeners();
    try {
      final result = await _links.respond(request.id, accept: accept);
      if (result is Ok<void>) {
        _requestList = _requestList
            .where((r) => r.id != request.id)
            .toList(growable: false);
      }
      return result;
    } finally {
      _responding.remove(request.id);
      notifyListeners();
    }
  }

  Future<Result<void>> _fetch() async {
    final result = await _links.incomingRequests();
    return switch (result) {
      Ok<List<TeamLinkRequest>>(:final value) => _apply(value),
      Err<List<TeamLinkRequest>>(:final error) => _fail(error),
    };
  }

  Result<void> _apply(List<TeamLinkRequest> value) {
    _requestList = value;
    return const Ok<void>(null);
  }

  Result<void> _fail(AppError error) => Err<void>(error);
}
