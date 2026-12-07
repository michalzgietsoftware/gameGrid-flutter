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

  /// One league owned by the signed-in user. Other users' leagues (even public ones) are NotFound.
  Future<Result<League>> getMine(String leagueId);

  Future<Result<League>> create(CreateLeagueInput input);

  /// Sets `archived_at`. A PLANNED league is refused with `Conflict(leagueStateForbidsArchive)` (S23).
  Future<Result<void>> archive(String leagueId);

  /// Deletes the league and, through the database cascade, its teams and matches. Only a PLANNED
  /// league may be deleted; any other status is refused with `Conflict(leagueStateForbidsDelete)` (S23).
  Future<Result<void>> delete(String leagueId);
}
