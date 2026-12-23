import '../domain/result.dart';
import '../domain/result_policy.dart';
import '../models/match.dart';
import '../models/match_detail.dart';
import '../models/result_input.dart';
import '../models/result_proposal.dart';

/// Match data for a league (S33 read part; result submission S35, public detail S42).
///
/// [listByLeague] returns the matches ordered by `scheduled_at` ascending, each with its two teams
/// embedded. [status] limits the result to one status when given. Implemented by
/// `supabase/supabase_match_service.dart`; tests use `test/fakes/fake_match_service.dart`.
abstract class MatchService {
  /// The matches of [leagueId]. An id that is not a uuid, or an unknown league, is `NotFound`.
  Future<Result<List<Match>>> listByLeague(
    String leagueId, {
    MatchStatus? status,
  });

  /// One match with its teams and league, for the public match page (S42). Works without a session.
  ///
  /// An unknown or malformed id is `NotFound`. A match of a private league is `NotFound` for every
  /// viewer except the owner, also when signed out: existence is not revealed.
  Future<Result<MatchDetail>> getDetail(String matchId);

  /// Enters the result of one match of [leagueId] and sets its status to FINISHED. Returns the updated
  /// match.
  ///
  /// The input is checked with the S34 rules first; a failure is `Validation` and nothing is sent.
  /// A match that does not belong to [leagueId] is `NotFound`. When [allowOverwrite] is false (the
  /// default since S69) and the match is already FINISHED, the database refuses the change and the
  /// call is `Conflict(resultAlreadySubmitted)`. A forced overwrite (true) is recorded by the audit
  /// trigger, not by the client.
  Future<Result<Match>> submitResult(
    String leagueId,
    String matchId,
    ResultInput input, {
    bool allowOverwrite = kAllowResultOverwrite,
  });

  /// Corrects the result of a FINISHED match of [leagueId] (S69). Only the league owner may do it; the
  /// database writes a `corrected` log row with [reason] (required, not blank). Returns the match.
  ///
  /// The input is checked with the S34 rules first; a blank [reason] is `Validation` and nothing is
  /// sent. A non-owner is `Forbidden`, a match of another league `NotFound`.
  Future<Result<Match>> correctResult(
    String leagueId,
    String matchId,
    ResultInput input, {
    required String reason,
  });

  /// The pending referee result of [matchId] (S107), or `Ok(null)` when nothing awaits the decision.
  /// Owner and admin only: any other caller gets `Forbidden`. A malformed id is `NotFound`.
  Future<Result<ResultProposal?>> proposalFor(String matchId);

  /// Owner or admin (S107, S65): approves the pending result. The result counts (standings, league status);
  /// the match becomes FINISHED. Refused with `Conflict(resultNotPending)` when already decided.
  Future<Result<void>> approveProposal(String matchId);

  /// Owner or admin (S107, S65): rejects the pending result. [reason] is optional (at most 500 characters).
  /// The match stops being live, so the owner may enter the result. Refused with `Conflict(resultNotPending)`.
  Future<Result<void>> rejectProposal(String matchId, {String? reason});

  /// The ids of the matches of [leagueId] with a pending result (S107, the schedule badge). Anyone who is
  /// not owner or admin gets an empty set, not an error.
  Future<Result<Set<String>>> pendingProposalMatchIds(String leagueId);
}
