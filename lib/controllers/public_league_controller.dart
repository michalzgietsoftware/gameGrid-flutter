import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/app_error.dart';
import '../domain/result.dart';
import '../models/league.dart';
import '../services/league_service.dart';
import '../services/match_service.dart';
import '../services/team_service.dart';
import 'base_controller.dart';
import 'schedule_list_controller.dart';
import 'standings_controller.dart';

/// Public league page (S45, `/public/leagues/:leagueId`): one public league for anyone.
///
/// [load] reads the league (S45 getPublic). On success it also loads [standings] and [schedule], which
/// the tabs show; their own errors stay in their state. NotFound (private, unknown or malformed id) and
/// other errors are kept in [error] and clear the league; the page decides the text. [isOwner] is read
/// at call time from the loaded league and [currentUserId], so the owner gets the admin link only.
class PublicLeagueController extends ChangeNotifier with LoadableController {
  PublicLeagueController(
    this._leagues,
    TeamService teams,
    MatchService matches,
    this.leagueId, {
    required this.currentUserId,
  }) : standings = StandingsController(teams, matches, leagueId),
       schedule = ScheduleListController(matches, leagueId);

  final LeagueService _leagues;
  final String leagueId;

  /// The signed-in user's id, or null for a visitor. Read on each [isOwner] call.
  final String? Function() currentUserId;

  /// Standings of the league, loaded with [load] (S39, read-only on the page).
  final StandingsController standings;

  /// Matches of the league for the Schedule tab, loaded with [load] (S33).
  final ScheduleListController schedule;

  League? _league;

  /// The loaded league, or null while loading or after a failed fetch.
  League? get league => _league;

  /// True when the last fetch found no visible league (the page shows the 404 page).
  bool get isNotFound => state == ViewState.error && error is NotFound;

  /// True when the signed-in viewer owns the loaded league. False while nothing is loaded and for a
  /// signed-out visitor.
  bool get isOwner {
    final loaded = _league;
    if (loaded == null) return false;
    final me = currentUserId();
    return me != null && me == loaded.userId;
  }

  /// First fetch, or retry after an error. Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  Future<Result<void>> _fetch() async {
    final result = await _leagues.getPublic(leagueId);
    switch (result) {
      case Ok<League>(:final value):
        _league = value;
        // The tabs' data loads with the league; a failure there is shown on its tab.
        unawaited(standings.load());
        unawaited(schedule.load());
        return const Ok<void>(null);
      case Err<League>(:final error):
        _league = null;
        return Err<void>(error);
    }
  }

  @override
  void dispose() {
    standings.dispose();
    schedule.dispose();
    super.dispose();
  }
}
