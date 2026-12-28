import '../domain/result.dart';
import '../models/league_invitation.dart';
import '../models/league_member.dart';

/// Invitations by e-mail to a league (S61). Every method returns a [Result].
///
/// [invite] goes through the Edge Function `invite-member` (S60), which checks the caller and the role;
/// [listPending] and [revoke] use the table under RLS (owner and admin, S59). The service applies no role
/// rules: `LeagueRules` decides what the UI offers. Implemented by
/// `supabase/supabase_invitation_service.dart`; tests use `test/fakes/fake_invitation_service.dart`.
abstract class InvitationService {
  /// Invites [email] to [leagueId] as [role] (admin or viewer). The address must already be trimmed.
  /// A current member is `Conflict(alreadyMember)`, a pending invitation to the address
  /// `Conflict(invitationDuplicatePending)`, too many invitations in an hour `Conflict(rateLimited)`.
  Future<Result<void>> invite(String leagueId, String email, LeagueRole role);

  /// The pending invitations of [leagueId]: not accepted, not revoked and not declined (S142), newest first. Expired ones are
  /// included; check [LeagueInvitation.isExpired].
  Future<Result<List<LeagueInvitation>>> listPending(String leagueId);

  /// Revokes the pending invitation [invitationId] (sets `revoked_at`). A row that is not pending or not
  /// visible to the caller is NotFound.
  Future<Result<void>> revoke(String invitationId);
}
