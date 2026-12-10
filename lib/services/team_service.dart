import '../domain/result.dart';
import '../models/team.dart';

/// Team data for a league: list, add, update and delete.
///
/// Every method returns a [Result]. Writes rely on RLS (the league owner may write its teams); the
/// service does not check the league status, the controller consults `LeagueRules` (S22). Duplicate
/// names are checked before the write, which is not atomic (no unique index). Implemented by
/// `supabase/supabase_team_service.dart`; tests use `test/fakes/fake_team_service.dart`.
abstract class TeamService {
  /// The teams of [leagueId], ordered by name.
  Future<Result<List<Team>>> list(String leagueId);

  /// Adds a team. A name already used in the league is `Conflict(duplicateTeamName)`.
  Future<Result<Team>> add(
    String leagueId, {
    required String name,
    String? logoUrl,
  });

  /// Changes the name and/or logo. At least one of [name], [logoUrl] or [clearLogo] is required, else
  /// `Validation`. [clearLogo] wins over [logoUrl] and sets the logo to null. A name used by another
  /// team of the league is `Conflict(duplicateTeamName)`.
  Future<Result<Team>> update(
    String teamId, {
    String? name,
    String? logoUrl,
    bool clearLogo = false,
  });

  /// Hard-deletes a team (SQL DELETE, S28 owner decision 2026-12-08). Allowed by RLS policy
  /// `teams_delete` for the league owner. A team that has matches is refused: the matches foreign
  /// key has no ON DELETE action, so the database raises 23503 and the error is mapped by
  /// `error_mapper.dart`. A row that does not exist (or is hidden by RLS) is `NotFound`.
  Future<Result<void>> delete(Team team);
}
