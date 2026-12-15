import '../domain/result.dart';
import '../models/league_member.dart';

/// Membership management of a league (S58, S122). Every method returns a [Result].
///
/// The database decides every call (the RPCs of S122 raise 42501 for a caller without the right
/// role); the service applies no role rules, `LeagueRules` decides what the UI offers. Implemented by
/// `supabase/supabase_league_member_service.dart`; tests use `test/fakes/fake_league_member_service.dart`.
abstract class LeagueMemberService {
  /// The members of [leagueId] with name and joined time, owner first, then admins, viewers by name
  /// (`list_league_members`). Owner and admins only; the e-mail is filled for the owner only.
  Future<Result<List<LeagueMember>>> list(String leagueId);

  /// Adds the confirmed user with [email] to [leagueId] as admin or viewer (`add_league_member_by_email`,
  /// owner only). An unknown address is `Conflict(userNotFound)`, a current member `Conflict(alreadyMember)`,
  /// more than 20 adds in an hour `Conflict(rateLimited)`.
  Future<Result<void>> addByEmail(
    String leagueId,
    String email,
    LeagueRole role,
  );

  /// Sets the role of [userId] in [leagueId] to admin or viewer (`change_league_member_role`, owner only).
  /// The owner row cannot change (`Conflict(ownerRowLocked)`); a non-member is NotFound.
  Future<Result<void>> changeRole(
    String leagueId,
    String userId,
    LeagueRole role,
  );

  /// Removes [userId] from [leagueId] (`remove_league_member`, owner only). The owner row cannot be removed.
  Future<Result<void>> remove(String leagueId, String userId);

  /// Removes the signed-in user from [leagueId] (`leave_league`). The owner cannot leave (Forbidden).
  Future<Result<void>> leave(String leagueId);
}
