import '../domain/result.dart';

/// Tournament and playoff actions of a league (S157; S152 extends this interface with the stage, draw and bracket calls).
///
/// Implemented by `supabase/supabase_tournament_service.dart`; tests use `test/fakes/fake_tournament_service.dart`.
abstract class TournamentService {
  /// Builds the playoff bracket of [leagueId] from the regular season table (RPC `generate_playoff_bracket`, owner or admin).
  /// This is the manual path of S145 section 8: no automation, after the tie dialog, or a reopened league. Returns the number
  /// of matches created (the first round; later rounds follow with the results).
  ///
  /// Errors: `Forbidden` (not owner or admin), `NotFound` (malformed id), `Conflict(businessRuleViolation)` for
  /// `playoff_tie_blocks` (a tie includes a place 1 to N: decide it with the owner's order first), `stage_not_ready` (no
  /// playoff, bracket exists, regular season not over) and the S151 locks, or `Unknown`.
  Future<Result<int>> generatePlayoffBracket(String leagueId);
}
