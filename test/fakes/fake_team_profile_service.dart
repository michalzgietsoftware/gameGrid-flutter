import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team_profile.dart';
import 'package:game_grid/services/team_profile_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [TeamProfileService] with the same rules as the Supabase service: the caller owns every
/// team it creates, [myTeams] lists the teams of [currentRole] holders only, the limit
/// ([teamLimit], default 3) refuses the create with `Conflict(teamLimitReached)`, an update without a
/// field is Validation, a delete of an unknown id is NotFound, and the last owner cannot leave.
///
/// Set the `*Error` fields to make a method fail with that [AppError]. Every call is recorded.
class FakeTeamProfileService implements TeamProfileService {
  FakeTeamProfileService({List<TeamProfile>? teams, this.teamLimit = 3})
    : teams = teams ?? <TeamProfile>[];

  final CallRecorder recorder = CallRecorder();

  /// Every team profile, with the caller's role on each.
  final List<TeamProfile> teams;

  /// Teams one user may manage (`max_teams_per_manager`).
  final int teamLimit;

  int _nextId = 1;

  AppError? myTeamsError;
  AppError? createError;
  AppError? updateError;
  AppError? deleteError;
  AppError? leaveError;

  @override
  Future<Result<List<TeamProfile>>> myTeams() async {
    recorder.record('myTeams');
    if (myTeamsError != null) return Err(myTeamsError!);
    final rows = teams.where((t) => t.myRole != null).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return Ok(rows);
  }

  @override
  Future<Result<TeamProfile>> create({
    required String name,
    String? city,
    String? description,
    required String declarationVersion,
  }) async {
    recorder.record('create', [name, city, description, declarationVersion]);
    if (createError != null) return Err(createError!);
    final managed = teams.where((t) => t.myRole != null).length;
    if (managed >= teamLimit) {
      return const Err(Conflict(ConflictKind.teamLimitReached));
    }
    final team = TeamProfile(
      id: 'profile-${_nextId++}',
      name: name,
      city: city,
      description: description,
      isPublic: false,
      myRole: TeamManagerRole.owner,
    );
    teams.add(team);
    return Ok(team);
  }

  @override
  Future<Result<TeamProfile>> update(
    String id, {
    String? name,
    String? city,
    String? description,
    bool? isPublic,
    bool clearCity = false,
    bool clearDescription = false,
  }) async {
    recorder.record('update', [id, name, city, description, isPublic]);
    if (updateError != null) return Err(updateError!);
    final hasField =
        name != null ||
        city != null ||
        description != null ||
        isPublic != null ||
        clearCity ||
        clearDescription;
    if (!hasField) return const Err(Validation({}, null));
    final index = teams.indexWhere((t) => t.id == id && t.myRole != null);
    if (index == -1) return const Err(NotFound());
    final current = teams[index];
    final updated = TeamProfile(
      id: current.id,
      name: name ?? current.name,
      city: clearCity ? null : (city ?? current.city),
      description: clearDescription
          ? null
          : (description ?? current.description),
      logoUrl: current.logoUrl,
      isPublic: isPublic ?? current.isPublic,
      myRole: current.myRole,
    );
    teams[index] = updated;
    return Ok(updated);
  }

  @override
  Future<Result<void>> delete(String id) async {
    recorder.record('delete', [id]);
    if (deleteError != null) return Err(deleteError!);
    final index = teams.indexWhere(
      (t) => t.id == id && t.myRole == TeamManagerRole.owner,
    );
    if (index == -1) return const Err(NotFound());
    teams.removeAt(index);
    return const Ok<void>(null);
  }

  @override
  Future<Result<void>> leave(String id) async {
    recorder.record('leave', [id]);
    if (leaveError != null) return Err(leaveError!);
    final index = teams.indexWhere((t) => t.id == id && t.myRole != null);
    if (index == -1) return const Err(NotFound());
    final current = teams[index];
    if (current.myRole == TeamManagerRole.owner) {
      return const Err(Conflict(ConflictKind.lastTeamOwner));
    }
    teams.removeAt(index);
    return const Ok<void>(null);
  }
}
