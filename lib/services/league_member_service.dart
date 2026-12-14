import '../domain/result.dart';
import '../models/league_member.dart';

/// Membership data of a league (S58): list the members, change a role, remove a member, leave.
///
/// Every method returns a [Result]. The service does not check the caller's role: RLS on
/// `league_members` is the boundary, and `LeagueRules` decides what the UI offers. Writes are not
/// allowed to clients yet (no write policy or RPC, see the S58 Backtrack), so they fail with
/// `Forbidden` until a later spec adds them. Implemented by `supabase/supabase_league_member_service.dart`;
/// tests use `test/fakes/fake_league_member_service.dart`.
abstract class LeagueMemberService {
  /// The members of [leagueId], oldest membership first. Visible to the owner and admins (RLS); a
  /// viewer sees only their own row.
  Future<Result<List<LeagueMember>>> list(String leagueId);

  /// Sets the role of [userId] in [leagueId]. A membership that does not exist is NotFound.
  Future<Result<void>> changeRole(
    String leagueId,
    String userId,
    LeagueRole role,
  );

  /// Removes [userId] from [leagueId]. A membership that does not exist is NotFound.
  Future<Result<void>> remove(String leagueId, String userId);

  /// Removes the signed-in user from [leagueId]. A membership that does not exist is NotFound.
  Future<Result<void>> leave(String leagueId);
}
