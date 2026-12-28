import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/services/team_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [TeamService] with the same duplicate and validation rules as the Supabase service:
/// names are unique per league (exact match), an update excludes the team itself, an update without
/// any field is Validation, and an unknown team id is NotFound. The league status is not checked
/// (the service does not check it either).
///
/// Set [listError] and the other `*Error` fields to make a method fail with that [AppError].
/// Every call is recorded in [recorder].
class FakeTeamService implements TeamService {
  FakeTeamService({List<Team>? teams, CallRecorder? recorder})
    : teams = teams ?? <Team>[],
      recorder = recorder ?? CallRecorder();

  /// Every call. Pass one recorder to the link fake too to see the order of both services.
  final CallRecorder recorder;

  /// Every team, of every league.
  final List<Team> teams;

  int _nextId = 1;

  AppError? listError;
  AppError? addError;
  AppError? updateError;
  AppError? deleteError;

  @override
  Future<Result<List<Team>>> list(String leagueId) async {
    recorder.record('list', [leagueId]);
    if (listError != null) return Err(listError!);
    final rows = teams.where((t) => t.leagueId == leagueId).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return Ok(rows);
  }

  @override
  Future<Result<Team>> add(
    String leagueId, {
    required String name,
    String? logoUrl,
  }) async {
    recorder.record('add', [leagueId, name, logoUrl]);
    if (addError != null) return Err(addError!);
    if (_nameTaken(leagueId, name)) {
      return const Err(Conflict(ConflictKind.duplicateTeamName));
    }
    final team = Team(
      id: 'team-${_nextId++}',
      leagueId: leagueId,
      name: name,
      logoUrl: logoUrl,
    );
    teams.add(team);
    return Ok(team);
  }

  @override
  Future<Result<Team>> update(
    String teamId, {
    String? name,
    String? logoUrl,
    bool clearLogo = false,
  }) async {
    recorder.record('update', [teamId, name, logoUrl, clearLogo]);
    if (updateError != null) return Err(updateError!);
    if (name == null && logoUrl == null && !clearLogo) {
      return const Err(Validation({}, null));
    }
    final index = teams.indexWhere((t) => t.id == teamId);
    if (index == -1) return const Err(NotFound());
    final current = teams[index];
    if (name != null && _nameTaken(current.leagueId, name, exceptId: teamId)) {
      return const Err(Conflict(ConflictKind.duplicateTeamName));
    }
    final updated = Team(
      id: current.id,
      leagueId: current.leagueId,
      name: name ?? current.name,
      logoUrl: clearLogo ? null : (logoUrl ?? current.logoUrl),
      teamProfileId: current.teamProfileId,
    );
    teams[index] = updated;
    return Ok(updated);
  }

  @override
  Future<Result<void>> delete(Team team) async {
    recorder.record('delete', [team]);
    if (deleteError != null) return Err(deleteError!);
    final index = teams.indexWhere((t) => t.id == team.id);
    if (index == -1) return const Err(NotFound());
    teams.removeAt(index);
    return const Ok<void>(null);
  }

  /// Sets the link of the entry [teamId] to [teamProfileId], as an accepted link request does on the
  /// server. Not a recorded call: the link fake calls it.
  void linkProfile(String teamId, String teamProfileId) {
    final index = teams.indexWhere((t) => t.id == teamId);
    if (index == -1) return;
    final current = teams[index];
    teams[index] = Team(
      id: current.id,
      leagueId: current.leagueId,
      name: current.name,
      logoUrl: current.logoUrl,
      teamProfileId: teamProfileId,
      addedForLink: current.addedForLink,
      linkDeclinedAt: current.linkDeclinedAt,
    );
  }

  /// Sets the decline mark of the entry [teamId] (S140) as the server does on a declined invitation, or
  /// clears it. Not a recorded call: the link fake calls it.
  void markDeclined(String teamId, {required bool declined}) {
    final index = teams.indexWhere((t) => t.id == teamId);
    if (index == -1) return;
    final current = teams[index];
    teams[index] = Team(
      id: current.id,
      leagueId: current.leagueId,
      name: current.name,
      logoUrl: current.logoUrl,
      teamProfileId: current.teamProfileId,
      addedForLink: current.addedForLink,
      linkDeclinedAt: declined ? DateTime.utc(2027, 1, 1) : null,
    );
  }

  /// Removes the entry [teamId] as the server does when an added entry's invitation is cancelled.
  void removeTeam(String teamId) => teams.removeWhere((t) => t.id == teamId);

  bool _nameTaken(String leagueId, String name, {String? exceptId}) => teams
      .any((t) => t.leagueId == leagueId && t.name == name && t.id != exceptId);
}
