import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/team.dart';
import '../models/team_link_request.dart';
import '../services/team_link_service.dart';
import '../services/team_service.dart';
import 'base_controller.dart';

/// Teams tab (S26): the teams of one league, and the mutations S27, S28 and S98 use.
///
/// [load] is the first fetch and the retry after an error; it shows [ViewState.loading]. A successful
/// add, update or remove refreshes the list in the background, so [teams] reflects the server. A
/// failed mutation returns its [Err] and leaves [teams] and the state as they were: the caller shows
/// the message. A failed background refresh after a successful mutation keeps the last list on screen
/// (the state stays ready) and sets [refreshError]; it never replaces the list with the error view.
/// The controller does not check the league status; the page consults `LeagueRules`.
///
/// With [links] (S98) each fetch also reads the pending link requests of the league into
/// [pendingByTeam]. A failure of that read is ignored: the list still shows, without the pending badge.
class TeamsController extends ChangeNotifier with LoadableController {
  TeamsController(this._service, this.leagueId, {this.links});

  final TeamService _service;

  /// The link service (S98), or null: link methods then refuse with no call and no pending map is read.
  final TeamLinkService? links;
  final String leagueId;

  List<Team> _teamList = const [];
  Map<String, TeamLinkRequest> _pending = const {};
  Map<String, TeamLinkRequest> _declined = const {};
  AppError? _refreshError;

  /// Team ids with a delete in flight (duplicate calls are refused).
  final Set<String> _removing = {};

  /// Team ids with a link change (revoke or unlink) in flight (duplicate calls are refused).
  final Set<String> _linkChanging = {};

  /// The teams of the last successful fetch, ordered by name (the service orders them).
  List<Team> get teams => List.unmodifiable(_teamList);

  /// The pending link request of each team (team id to request), from the last successful read.
  /// Empty for a viewer, who cannot read pending requests, and without [links].
  Map<String, TeamLinkRequest> get pendingByTeam => Map.unmodifiable(_pending);

  /// The declined invitation of each entry (S140, team id to request), from the last successful read.
  /// Empty for a viewer and without [links]. The renewal reads the profile from it.
  Map<String, TeamLinkRequest> get declinedByTeam =>
      Map.unmodifiable(_declined);

  /// The teams that count for the schedule and the start conditions: the entries without a declined
  /// invitation (S140, `Team.isDeclined`).
  int get activeTeamCount => _teamList.where((team) => !team.isDeclined).length;

  /// The error of the last background refresh that failed, or null. Cleared by the next successful
  /// fetch. The list stays on screen while this is set.
  AppError? get refreshError => _refreshError;

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Adds a team, then refreshes the list. A [Conflict] (duplicate name) is returned as is.
  Future<Result<Team>> add(String name, String? logoUrl) async {
    final result = await _service.add(leagueId, name: name, logoUrl: logoUrl);
    if (result is Ok<Team>) await _refresh();
    return result;
  }

  /// Changes the name and/or logo of [team], then refreshes the list. [clearLogo] removes the logo
  /// and wins over [logoUrl].
  Future<Result<Team>> update(
    Team team, {
    String? name,
    String? logoUrl,
    bool clearLogo = false,
  }) async {
    final result = await _service.update(
      team.id,
      name: name,
      logoUrl: logoUrl,
      clearLogo: clearLogo,
    );
    if (result is Ok<Team>) await _refresh();
    return result;
  }

  /// Hard-deletes [team] (S28: SQL DELETE), then refreshes the list. The league status is not checked
  /// here: a frozen league returns the service's `Conflict(leagueStateForbidsTeamChange)` and the list
  /// stays as it was. A team with matches fails at the database and is returned as the service's
  /// error. A second call for a team whose request is still in flight returns at once without a
  /// service call.
  Future<Result<void>> remove(Team team) async {
    if (!_removing.add(team.id)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    try {
      final result = await _service.delete(team);
      if (result is Ok<void>) await _refresh();
      return result;
    } finally {
      _removing.remove(team.id);
    }
  }

  /// Cancels the pending link request of [team] (S98, league owner or admin), then refreshes the list.
  /// Without [links] or without a pending request there is nothing to revoke: the result is a Conflict
  /// with no call. A second call for a team whose change is still in flight is refused the same way.
  Future<Result<void>> revokeRequest(Team team) async {
    final service = links;
    if (service == null) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    final request = _pending[team.id];
    if (request == null) {
      return const Err(Conflict(ConflictKind.linkRequestNotPending));
    }
    if (!_linkChanging.add(team.id)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    try {
      final result = await service.revoke(request.id);
      if (result is Ok<void>) await _refresh();
      return result;
    } finally {
      _linkChanging.remove(team.id);
    }
  }

  /// Removes the link of [team] (S98, league owner or admin), then refreshes the list. A second call
  /// for a team whose change is still in flight is refused with no call.
  Future<Result<void>> unlink(Team team) async {
    final service = links;
    if (service == null) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    if (!_linkChanging.add(team.id)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    try {
      final result = await service.unlink(team.id);
      if (result is Ok<void>) await _refresh();
      return result;
    } finally {
      _linkChanging.remove(team.id);
    }
  }

  /// Renews the invitation of a declined entry (S140, league owner or admin): a new pending request to the
  /// profile of its declined request. Without [links] or without a declined request the result is a
  /// Conflict with no call. A second call for a team whose change is still in flight is refused the same way.
  Future<Result<void>> renewInvitation(Team team) async {
    final service = links;
    if (service == null) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    final request = _declined[team.id];
    if (request == null) {
      return const Err(Conflict(ConflictKind.linkRequestNotPending));
    }
    if (!_linkChanging.add(team.id)) {
      return const Err(Conflict(ConflictKind.businessRuleViolation));
    }
    try {
      final result = await service.requestLink(
        teamId: team.id,
        teamProfileId: request.teamProfileId,
      );
      if (result is Ok<TeamLinkResult>) await _refresh();
      return switch (result) {
        Ok<TeamLinkResult>() => const Ok<void>(null),
        Err<TeamLinkResult>(:final error) => Err<void>(error),
      };
    } finally {
      _linkChanging.remove(team.id);
    }
  }

  /// Quiet re-read of the list and the pending requests (S98), for a change made outside this
  /// controller: a link request after an add changes the badges, not the list the add returned. Never
  /// enters [ViewState.loading]; a failure is kept in [refreshError] and never thrown.
  Future<void> refresh() => _refresh();

  /// Background refresh after a mutation. Never enters [ViewState.loading]. On failure the list and
  /// the state stay as they were and [refreshError] is set.
  Future<void> _refresh() async {
    final result = await _service.list(leagueId);
    switch (result) {
      case Ok<List<Team>>(:final value):
        await run(() async {
          await _loadPending();
          return _apply(value);
        }, showLoading: false);
      case Err<List<Team>>(:final error):
        _refreshError = error;
        notifyListeners();
    }
  }

  Future<Result<void>> _fetch() async {
    final result = await _service.list(leagueId);
    return switch (result) {
      Ok<List<Team>>(:final value) => await _fetched(value),
      Err<List<Team>>(:final error) => _fail(error),
    };
  }

  Future<Result<void>> _fetched(List<Team> value) async {
    await _loadPending();
    return _apply(value);
  }

  /// Reads the pending and the declined requests of the league (S140 adds the declined ones). A failure
  /// is ignored: each map keeps its last value.
  Future<void> _loadPending() async {
    final service = links;
    if (service == null) return;
    final pending = await service.pendingForLeague(leagueId);
    if (pending case Ok<List<TeamLinkRequest>>(:final value)) {
      _pending = {for (final request in value) request.teamId: request};
    }
    final declined = await service.declinedForLeague(leagueId);
    if (declined case Ok<List<TeamLinkRequest>>(:final value)) {
      _declined = {for (final request in value) request.teamId: request};
    }
  }

  Result<void> _apply(List<Team> value) {
    _teamList = value;
    _refreshError = null;
    return const Ok<void>(null);
  }

  Result<void> _fail(AppError error) => Err<void>(error);
}
