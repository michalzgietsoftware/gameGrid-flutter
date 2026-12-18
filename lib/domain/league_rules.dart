import '../models/league.dart';
import '../models/league_member.dart';
import 'app_error.dart';
import 'feature_flags.dart';
import 'start_readiness.dart';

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

  /// Minimum number of teams for a schedule (S30) and for a league to start (S132). The database
  /// predicate `league_start_conditions_met` repeats this number; keep the two in step.
  static const int minTeams = 4;

  /// Teams may be added, edited or deleted. With lifecycle on, only while PLANNED.
  bool canModifyTeams(League league) => teamChangeBlocker(league) == null;

  /// The schedule may be generated: teams may be modified and there are at least [minTeams] teams.
  bool canGenerateSchedule(League league, int teamCount) =>
      canModifyTeams(league) && teamCount >= minTeams;

  /// The start date may be changed (S132): not archived, and PLANNED (with lifecycle on).
  bool canEditStartDate(League league) =>
      league.archivedAt == null && startDateBlocker(league) == null;

  /// Owner and admin may change the start date (S132, state rule applies).
  bool canEditStartDateAsRole(League league, LeagueRole? role) =>
      _canEditAsRole(role) && canEditStartDate(league);

  /// Why changing the start date is blocked by the league state, or null. Only applies with lifecycle
  /// on. The database guard (`leagues_guard_start_date`) refuses a non-PLANNED change whatever the flag.
  ConflictKind? startDateBlocker(League league) {
    if (!flags.lifecycle) return null;
    return league.status == LeagueStatus.planned
        ? null
        : ConflictKind.leagueStateForbidsStartDateChange;
  }

  /// Where a PLANNED league stands for its start (S132), from the loaded team count and schedule.
  /// [now] is the clock; a start date is reached on its local calendar day or earlier.
  StartReadiness startReadiness(
    League league, {
    required int teamCount,
    required bool hasSchedule,
    required DateTime now,
  }) {
    final startDay = league.startDate.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    return StartReadiness(
      planned: league.status == LeagueStatus.planned,
      teamCount: teamCount,
      hasSchedule: hasSchedule,
      startDateReached: !DateTime(
        startDay.year,
        startDay.month,
        startDay.day,
      ).isAfter(today),
    );
  }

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

  // Role-aware rules (S58). [role] is the caller's role in the league, null for a non-member. A role
  // only narrows what the caller may do; the state rules above still apply on top. The existing
  // methods take no role and keep their meaning for owner-only screens.

  /// Owner only: a league is deleted by its owner, whatever the admins may do.
  bool canDeleteAsRole(League league, LeagueRole? role) =>
      role == LeagueRole.owner && canDelete(league);

  /// Owner only: archiving is the owner's decision (rbac.md, S55 Backtrack).
  bool canArchiveAsRole(League league, LeagueRole? role) =>
      role == LeagueRole.owner && canArchive(league);

  /// Owner only: adding, removing or re-roling an owner. Not state-dependent.
  bool canManageOwnersAsRole(LeagueRole? role) => role == LeagueRole.owner;

  /// Owner and admin: teams may be changed (state rule applies).
  bool canModifyTeamsAsRole(League league, LeagueRole? role) =>
      _canEditAsRole(role) && canModifyTeams(league);

  /// Owner and admin: the schedule may be generated (state and team-count rules apply).
  bool canGenerateScheduleAsRole(
    League league,
    int teamCount,
    LeagueRole? role,
  ) => _canEditAsRole(role) && canGenerateSchedule(league, teamCount);

  /// Owner and admin: results may be entered (not archived). A viewer or a non-member may not.
  bool canEnterResultsAsRole(League league, LeagueRole? role) =>
      _canEditAsRole(role) && canEnterResults(league);

  /// Owner only (S69): a FINISHED result is corrected by the owner, never by an admin. Not archived.
  bool canCorrectResultAsRole(League league, LeagueRole? role) =>
      role == LeagueRole.owner && canEnterResults(league);

  /// Owner and admin see the Members tab and the member list (S123). A viewer and a non-member do not.
  bool canViewMembersAsRole(LeagueRole? role) => _canEditAsRole(role);

  /// Owner and admin link and unlink league entries to team profiles (S98). Not blocked by the league
  /// status: a link change is metadata only (S94).
  bool canManageTeamLinksAsRole(LeagueRole? role) => _canEditAsRole(role);

  /// Owner only: members are added, re-roled and removed (S123, `add_league_member_by_email` and the rest).
  bool canManageMembersAsRole(LeagueRole? role) => role == LeagueRole.owner;

  /// Owner and admin may change league content; a viewer and a non-member have no mutation controls.
  static bool _canEditAsRole(LeagueRole? role) =>
      role == LeagueRole.owner || role == LeagueRole.admin;
}
