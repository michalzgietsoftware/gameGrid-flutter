import '../domain/result.dart';
import '../models/schedule_options.dart';

/// Schedule generation for one league (S31, legacy API-SCHEDULE-GENERATE; options from S84).
///
/// [generate] checks the preconditions (4 to 30 teams, no FINISHED match), builds the pairings and
/// the dates from [ScheduleOptions] with the pure domain (`lib/domain/schedule`) and calls the RPC
/// `generate_league_schedule`, which replaces the SCHEDULED matches of the league atomically. The
/// league status is not checked here: the controller and the page do. Implemented by
/// `supabase/supabase_schedule_service.dart`; tests use `test/fakes/fake_schedule_service.dart`.
abstract class ScheduleService {
  /// Regenerates the schedule of [leagueId] with the dates and times of [options]. Returns the
  /// number of matches created (`n * (n - 1)`).
  ///
  /// Errors: `NotFound` (no such league, or not visible to the caller), `Conflict(notEnoughTeams)`,
  /// `Conflict(tooManyTeams)`, `Conflict(scheduleAlreadyStarted)`, `Conflict(scheduleWindowInvalid)`
  /// (the window cannot hold all matches), `Forbidden` (not the owner), or `Unknown` when the
  /// database reports a failure.
  Future<Result<int>> generate(
    String leagueId, {
    required ScheduleOptions options,
  });
}
