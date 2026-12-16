import '../domain/result.dart';
import '../models/invitation_acceptance.dart';

/// Accepting a league invitation (S62). Implemented by `supabase/supabase_invitation_accept_service.dart`;
/// tests use `test/fakes/fake_invitation_accept_service.dart`.
abstract class InvitationAcceptService {
  /// Accepts the invitation with the raw [token] from the invitation link (`accept_league_invitation`).
  ///
  /// The database checks the token and the caller's e-mail address. A refusal is a [Conflict] with
  /// the invitation kind (invalid, revoked, already accepted, expired, e-mail mismatch); no session is
  /// `Unauthenticated`. The token is sent to the database and never logged or put into an error text.
  Future<Result<InvitationAcceptance>> accept(String token);
}
