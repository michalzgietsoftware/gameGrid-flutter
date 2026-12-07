import '../models/league.dart';
import 'app_error.dart';
import 'feature_flags.dart';

/// Lifecycle gating for a league: what the owner may do given its status and the feature flags.
///
/// Pure and read-only: no method mutates the [League]. Methods that return a [ConflictKind] give
/// the reason an action is blocked by the league's state (null when allowed). A flag that
/// switches an action off is not a state conflict, so it yields null there and is checked by the
/// matching `can*` method only.
///
/// The database does not enforce status yet (see S22 open questions); this is client feedback.
class LeagueRules {
  const LeagueRules(this.flags);

  final FeatureFlags flags;

  /// Teams may be added, edited or deleted. With lifecycle on, only while PLANNED.
  bool canModifyTeams(League league) => teamChangeBlocker(league) == null;

  /// The schedule may be generated: teams may be modified and there are at least 4 teams.
  bool canGenerateSchedule(League league, int teamCount) =>
      canModifyTeams(league) && teamCount >= 4;

  /// The league may be deleted: PLANNED and the `league.deleteLeague` flag is on.
  bool canDelete(League league) =>
      flags.deleteLeague && deleteBlocker(league) == null;

  /// The league may be archived: STARTED or FINISHED and the `league.lifecycle` flag is on.
  bool canArchive(League league) =>
      flags.lifecycle && archiveBlocker(league) == null;

  /// Why deleting is blocked by the league state, or null when the state allows it.
  ConflictKind? deleteBlocker(League league) =>
      league.status == LeagueStatus.planned
      ? null
      : ConflictKind.leagueStateForbidsDelete;

  /// Why archiving is blocked by the league state, or null when the state allows it.
  ConflictKind? archiveBlocker(League league) =>
      league.status == LeagueStatus.planned
      ? ConflictKind.leagueStateForbidsArchive
      : null;

  /// Why changing teams is blocked by the league state, or null. Only applies with lifecycle on.
  ConflictKind? teamChangeBlocker(League league) {
    if (!flags.lifecycle) return null;
    return league.status == LeagueStatus.planned
        ? null
        : ConflictKind.leagueStateForbidsTeamChange;
  }
}
