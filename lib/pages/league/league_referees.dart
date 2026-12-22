import 'package:flutter/widgets.dart';

import '../../app_dependencies.dart';
import '../../controllers/match_referee_controller.dart';

/// The referee controller of the league page (S64): created and loaded on first use for a member of
/// the league, shared by the schedule tab and disposed with the page. Null without the referee services.
class LeagueReferees {
  MatchRefereeController? _controller;

  /// The controller for [leagueId], created and loaded once. Null without the referee services.
  MatchRefereeController? of(BuildContext context, String leagueId) {
    final deps = Dependencies.of(context);
    final service = deps.matchReferees;
    final favourites = deps.favouriteReferees;
    if (service == null || favourites == null) return null;
    return _controller ??= MatchRefereeController(leagueId, service, favourites)
      ..load();
  }

  /// Drops the controller; the next [of] creates a new one (a different league on the same page).
  void dispose() {
    _controller?.dispose();
    _controller = null;
  }
}
