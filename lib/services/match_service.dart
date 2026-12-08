import '../domain/result.dart';
import '../domain/result_policy.dart';
import '../models/match.dart';
import '../models/match_detail.dart';
import '../models/result_input.dart';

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
  /// A match that does not belong to [leagueId] is `NotFound`. When [allowOverwrite] is false and the
  /// match is already FINISHED, the call is `Conflict(resultAlreadySubmitted)`. Overwrites are
  /// recorded by the database audit trigger, not by the client.
  Future<Result<Match>> submitResult(
    String leagueId,
    String matchId,
    ResultInput input, {
    bool allowOverwrite = kAllowResultOverwrite,
  });
}
