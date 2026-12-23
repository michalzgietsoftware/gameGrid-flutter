import '../domain/result.dart';
import '../models/match_live.dart';
import '../models/referee_invite.dart';

/// Live state of a match and the owner's referee actions (S86 SMYLE side).
///
/// [getLive] reads the `match_live` row: anyone the RLS lets see the match, signed in or not. The
/// referee RPCs (`start_match`, `push_match_live`, `claim_match_referee`, `submit_match_result`) are
/// called by VolleyRef only, so there is no Dart wrapper for them here. Implemented by
/// `supabase/supabase_match_live_service.dart`; tests use `test/fakes/fake_match_live_service.dart`.
abstract class MatchLiveService {
  /// The live row of [matchId], or `Ok(null)` when the match is not live. A malformed id is `NotFound`.
  Future<Result<MatchLive?>> getLive(String matchId);

  /// True when a referee result of [matchId] awaits the owner's decision (S107, the public "awaiting
  /// confirmation" label). Works without a session, for the same matches the viewer may see. Returns only
  /// this flag: no score, referee or status.
  Future<Result<bool>> isAwaitingConfirmation(String matchId);

  /// Owner only: issues a referee claim token for a match that has not started. Returns the plain token
  /// once. Older open invites of the match stop working. Refused with `Conflict(matchAlreadyStarted)` or
  /// `Conflict(matchFinished)`; a non-owner gets `Forbidden`.
  Future<Result<RefereeInvite>> createRefereeInvite(String matchId);

  /// Owner only: undoes a mistaken start. Clears `started_at`, deletes the live row and revokes the open
  /// invites. Refused with `Conflict(matchNotStarted)` when the match is not live.
  Future<Result<void>> abortLiveMatch(String matchId);
}
