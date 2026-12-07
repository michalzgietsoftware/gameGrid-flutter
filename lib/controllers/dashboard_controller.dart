import 'package:flutter/foundation.dart';

import '../domain/result.dart';
import '../models/league_summary.dart';
import '../services/league_service.dart';
import 'base_controller.dart';

/// Dashboard (S19): the signed-in user's non-archived leagues grouped by status.
///
/// [load] is the first fetch and shows the loading state. [refresh] reloads in the background: the
/// groups already on screen stay until the new list arrives, and a failed refresh keeps them too.
/// A failed [load] leaves [groups] empty; [load] again is the retry.
class DashboardController extends ChangeNotifier with LoadableController {
  DashboardController(this._leagues);

  final LeagueService _leagues;

  GroupedLeagues _groups = const GroupedLeagues(
    planned: [],
    started: [],
    finished: [],
  );
  bool _hasLoaded = false;

  /// The leagues of the last successful fetch, by status, newest first inside each group.
  GroupedLeagues get groups => _groups;

  /// Number of leagues in all three groups.
  int get total =>
      _groups.planned.length + _groups.started.length + _groups.finished.length;

  /// True once a fetch succeeded. The page keeps showing data after this, even while refreshing.
  bool get hasLoaded => _hasLoaded;

  /// First load (or retry after an error). Shows [ViewState.loading].
  Future<void> load() => run(_fetch);

  /// Background reload. Does not enter [ViewState.loading]; see the class comment.
  Future<void> refresh() => run(_fetch, showLoading: false);

  Future<Result<void>> _fetch() async {
    final result = await _leagues.listMine();
    return switch (result) {
      Ok<GroupedLeagues>(:final value) => _apply(value),
      Err<GroupedLeagues>(:final error) => Err<void>(error),
    };
  }

  Result<void> _apply(GroupedLeagues value) {
    _groups = value;
    _hasLoaded = true;
    return const Ok<void>(null);
  }
}
