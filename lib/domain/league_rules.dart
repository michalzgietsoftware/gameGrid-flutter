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

  /// Match results may be entered or corrected (S36): any match of a league that is not archived.
  /// Legacy DLG-ADD-RESULT opens for every match, FINISHED ones included (overwrite policy is S35).
  bool canEnterResults(League league) => league.archivedAt == null;

  /// The league may be deleted: PLANNED and the `league.deleteLeague` flag is on.
  bool canDelete(League league) => canDeleteStatus(league.status);

  /// The league may be archived: STARTED or FINISHED and the `league.lifecycle` flag is on.
  bool canArchive(League league) => canArchiveStatus(league.status);

  /// [canDelete] for a list row, which carries the status but not the whole league (S23).
  bool canDeleteStatus(LeagueStatus status) =>
      flags.deleteLeague && deleteBlockerForStatus(status) == null;

  /// [canArchive] for a list row, which carries the status but not the whole league (S23).
  bool canArchiveStatus(LeagueStatus status) =>
      flags.lifecycle && archiveBlockerForStatus(status) == null;

  /// Why deleting is blocked by the league state, or null when the state allows it.
  ConflictKind? deleteBlocker(League league) =>
      deleteBlockerForStatus(league.status);

  /// Why archiving is blocked by the league state, or null when the state allows it.
  ConflictKind? archiveBlocker(League league) =>
      archiveBlockerForStatus(league.status);

  /// [deleteBlocker] for a status alone (S23). Deleting is allowed only while PLANNED.
  ConflictKind? deleteBlockerForStatus(LeagueStatus status) =>
      status == LeagueStatus.planned
      ? null
      : ConflictKind.leagueStateForbidsDelete;

  /// [archiveBlocker] for a status alone (S23). Archiving is refused while PLANNED.
  ConflictKind? archiveBlockerForStatus(LeagueStatus status) =>
      status == LeagueStatus.planned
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
