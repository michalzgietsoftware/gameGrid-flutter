import '../domain/result.dart';
import '../models/match_referee.dart';
import '../models/my_referee_assignment.dart';

/// Referee assignments of a league and the referee role of the signed-in user (S64, on the S63 RPCs).
///
/// Every method returns a [Result]. The database decides every rule: owner or admin for assign and
/// unassign, the referee role for assign, and a match that has not started for assign and unassign.
/// Implemented by `supabase/supabase_match_referee_service.dart`; tests use `test/fakes/fake_match_referee_service.dart`.
abstract class MatchRefereeService {
  /// The assignments of every match of [leagueId]: the active one (pending or confirmed) or else the last
  /// inactive one. A caller who is not a member of the league is `Forbidden`.
  Future<Result<List<MatchReferee>>> listForLeague(String leagueId);

  /// Gives the slot of [matchId] to [refereeUserId] as pending. Owner or admin only. A user without the
  /// referee role is `Conflict(notAReferee)`; a match with an active referee is
  /// `Conflict(matchAlreadyHasReferee)`.
  Future<Result<MatchReferee>> assign(String matchId, String refereeUserId);

  /// Frees the slot of [matchId]. Owner or admin only. A live match is `Conflict(matchIsLive)`.
  Future<Result<void>> unassign(String matchId);

  /// Withdraws the referee role of the signed-in user, which declines their open assignments (S63, S137).
  /// Only the platform owner grants the role (decision 0023), so the app never turns it on: the database
  /// refuses `set_referee_capability(true)` with `role_granted_by_admin`.
  Future<Result<void>> withdrawRefereeCapability();

  /// The signed-in referee's pending and confirmed assignments of unfinished matches (S106).
  Future<Result<List<MyRefereeAssignment>>> myAssignments();

  /// Accepts (confirmed) or declines (declined) the caller's assignment of [matchId] (S106). Declining a
  /// confirmed assignment withdraws from it. A match that has started is `Conflict(matchAlreadyStarted)`.
  Future<Result<void>> respond(String matchId, {required bool accept});
}
