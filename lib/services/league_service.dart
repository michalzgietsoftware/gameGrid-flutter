import '../domain/result.dart';
import '../models/league.dart';
import '../models/league_summary.dart';

/// Input of [LeagueService.create]. The owner is the signed-in user, not an input.
class CreateLeagueInput {
  const CreateLeagueInput({
    required this.name,
    required this.seasonName,
    required this.startDate,
    this.isPublic = false,
  });

  final String name;
  final String seasonName;
  final DateTime startDate;
  final bool isPublic;
}

/// League data for the signed-in owner: list, read, create, archive and delete.
///
/// Every method returns a [Result]; controllers never see a raw exception. Owner-scoped queries keep
/// an explicit `user_id` filter because RLS also exposes other users' public leagues. Implemented by
/// `supabase/supabase_league_service.dart`; tests use `test/fakes/fake_league_service.dart`.
abstract class LeagueService {
  /// The signed-in user's non-archived leagues, grouped by status.
  Future<Result<GroupedLeagues>> listMine();

  /// One league the signed-in user is a member of, in any role (owner, admin, viewer; S133). The
  /// caller's role is in `League.myRole`. A league without a membership of the caller (even a public
  /// one) is NotFound.
  Future<Result<League>> getMine(String leagueId);

  /// One public league for anyone, signed in or not (S45). Private and unknown leagues (and a malformed
  /// id) are NotFound, never Forbidden. The row is read without a user filter; RLS and an explicit
  /// `is_public` check both apply.
  Future<Result<League>> getPublic(String leagueId);

  Future<Result<League>> create(CreateLeagueInput input);

  /// Sets `archived_at` as a compare-and-set on [expectedVersion] (S24): a league changed since the
  /// caller read it is refused with `Conflict(versionMismatch)` and not written. A PLANNED league is
  /// refused with `Conflict(leagueStateForbidsArchive)` (S23). A league that is gone or not the
  /// caller's is NotFound.
  Future<Result<void>> archive(String leagueId, int expectedVersion);

  /// Moves the league to [to] through `transition_league_status_safe` (S24), compare-and-set on
  /// [expectedVersion]. Returns the new version. Not exposed in the UI (owner-driven transitions are
  /// future work). Same-status and backward moves are `Conflict(invalidStatusTransition)`; a stale
  /// version is `Conflict(versionMismatch)`; a non-admin is Forbidden.
  Future<Result<int>> transitionStatus(
    String leagueId,
    int expectedVersion,
    LeagueStatus to,
  );

  /// Deletes the league and, through the database cascade, its teams and matches. Only a PLANNED
  /// league may be deleted; any other status is refused with `Conflict(leagueStateForbidsDelete)` (S23).
  Future<Result<void>> delete(String leagueId);

  /// Sets `is_public` on a league the signed-in user may change: the owner or an admin (S87, S133; RLS
  /// decides). Returns the updated league. A league that is not visible to the caller, or does not
  /// exist, is NotFound.
  Future<Result<League>> setPublic(String leagueId, bool isPublic);

  /// Sets `start_date` of a league the caller may change (owner or admin, S132). Only a PLANNED league
  /// may change its date: any other state is refused with `Conflict(leagueStateForbidsStartDateChange)`
  /// (the database guard). Returns the updated league. The date is sent as the instant given, like create.
  Future<Result<League>> updateStartDate(String leagueId, DateTime startDate);
}
