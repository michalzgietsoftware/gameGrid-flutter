import '../domain/result.dart';

/// One row of the SQL view `league_standings` (S39). Test and parity use only: the app computes the
/// standings in Dart (S38), and no production screen calls this service.
///
/// The view has no team name. The numeric fields are plain integers here; a null from the database
/// (a sum over a team without matches) is mapped to 0.
class StandingsViewRow {
  const StandingsViewRow({
    required this.leagueId,
    required this.teamId,
    required this.matchesPlayed,
    required this.wins,
    required this.losses,
    required this.points,
    required this.setsWon,
    required this.setsLost,
  });

  final String leagueId;
  final String teamId;
  final int matchesPlayed;
  final int wins;
  final int losses;
  final int points;
  final int setsWon;
  final int setsLost;

  @override
  String toString() =>
      'StandingsViewRow($teamId, pts $points, $setsWon:$setsLost sets)';
}

/// Reads the rows of the SQL view `league_standings` for one league. Implemented by
/// `supabase/supabase_standings_view_service.dart`; not registered in `AppDependencies`.
abstract class StandingsViewService {
  /// The view rows of [leagueId], one per team. An id that is not a uuid is `NotFound`.
  Future<Result<List<StandingsViewRow>>> listByLeague(String leagueId);
}
