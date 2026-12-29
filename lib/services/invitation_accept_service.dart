import '../domain/result.dart';
import '../models/invitation_acceptance.dart';
import '../models/invitation_answer.dart';
import '../models/my_league_invitation.dart';

/// Accepting a league invitation (S62) and answering one in the app (S142). Implemented by
/// `supabase/supabase_invitation_accept_service.dart`; tests use `test/fakes/fake_invitation_accept_service.dart`.
abstract class InvitationAcceptService {
  /// Accepts the invitation with the raw [token] from the invitation link (`accept_league_invitation`).
  ///
  /// The database checks the token and the caller's e-mail address. A refusal is a [Conflict] with
  /// the invitation kind (invalid, revoked, declined, already accepted, expired, e-mail mismatch); no session is
  /// `Unauthenticated`. The token is sent to the database and never logged or put into an error text.
  Future<Result<InvitationAcceptance>> accept(String token);

  /// The pending invitations of the signed-in user (`my_league_invitations`, S142): not accepted, revoked or
  /// declined, not expired, and only when the account's e-mail is confirmed. Newest first.
  Future<Result<List<MyLeagueInvitation>>> myInvitations();

  /// Accepts ([accept] true) or declines the pending invitation [invitationId] (`respond_league_invitation`,
  /// S142). Refusals: an unconfirmed e-mail is `Conflict(invitationEmailNotConfirmed)`, a declined invitation
  /// `Conflict(invitationDeclined)`, the other invitation kinds as for [accept]; an unknown id is NotFound.
  Future<Result<InvitationAnswer>> respond(
    String invitationId, {
    required bool accept,
  });
}
