import '../domain/result.dart';
import '../models/referee_candidate.dart';

/// Favourite referees of a league and the referee search (S105, the picker of S64).
///
/// Every method returns a [Result]. The database decides every rule: owner and admin of the league only
/// (RLS and `search_referees`), and only a user with the referee role can be added. Implemented by
/// `supabase/supabase_favourite_referee_service.dart`; tests use `test/fakes/fake_favourite_referee_service.dart`.
abstract class FavouriteRefereeService {
  /// Favourites of [leagueId] first, then referees matching [query] (a name prefix of 3 or more characters,
  /// or an exact e-mail). An empty query gives the favourites only. At most 20 rows. The e-mail is never
  /// returned. A caller who is not owner or admin is `Forbidden`.
  Future<Result<List<RefereeCandidate>>> search(
    String leagueId, {
    String query = '',
  });

  /// Adds [refereeUserId] to the favourites of [leagueId]. Adding a favourite that is already there is
  /// success. A user without the referee role is `Conflict(businessRuleViolation)`.
  Future<Result<void>> add(String leagueId, String refereeUserId);

  /// Removes [refereeUserId] from the favourites of [leagueId]. Removing a row that is not there is success.
  Future<Result<void>> remove(String leagueId, String refereeUserId);
}
