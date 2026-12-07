import '../domain/result.dart';
import '../models/team.dart';

/// Team data for a league: list, add, update and anonymising delete.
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

  /// "Deletes" a team by renaming it to `[Deleted Team] <name>` and clearing its logo. The row is kept
  /// because matches refer to it. Never issues a SQL DELETE.
  Future<Result<void>> anonymizeDelete(Team team);
}
