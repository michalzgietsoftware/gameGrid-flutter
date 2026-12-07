import '../domain/result.dart';
import '../models/match.dart';

/// Match data for a league (S33 read part; result submission is S35, public detail S42).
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
}
