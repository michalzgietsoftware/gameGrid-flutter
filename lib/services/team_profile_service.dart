import '../domain/result.dart';
import '../models/team_profile.dart';

/// Team profiles of the manager side (S92): my teams, create, update, delete and leave.
///
/// Every method returns a [Result]. RLS is the boundary: managers read and update their teams, only
/// owners delete, and the limit (`max_teams_per_manager`) is enforced by the database trigger, which
/// reports `Conflict(teamLimitReached)`. Implemented by `supabase/supabase_team_profile_service.dart`;
/// tests use `test/fakes/fake_team_profile_service.dart`.
abstract class TeamProfileService {
  /// Teams the signed-in user manages, ordered by name. Without a session: `Unauthenticated`.
  Future<Result<List<TeamProfile>>> myTeams();

  /// Creates a team; the caller becomes its owner. The limit reached is `Conflict(teamLimitReached)`.
  Future<Result<TeamProfile>> create({
    required String name,
    String? city,
    String? description,
    required String declarationVersion,
  });

  /// Changes the given fields. A null argument keeps the field; [clearCity] and [clearDescription] set
  /// it to null (and win over the value). With no field at all the result is `Validation`.
  Future<Result<TeamProfile>> update(
    String id, {
    String? name,
    String? city,
    String? description,
    bool? isPublic,
    bool clearCity = false,
    bool clearDescription = false,
  });

  /// Deletes the team with its people and links. Owner only: for a manager the row is not visible to
  /// the delete, so the result is `NotFound`. Entries of leagues keep their snapshot name.
  Future<Result<void>> delete(String id);

  /// Removes the caller from the team. The last owner gets `Conflict(lastTeamOwner)`.
  Future<Result<void>> leave(String id);
}
