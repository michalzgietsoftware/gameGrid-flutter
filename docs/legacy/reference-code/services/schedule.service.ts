import type { Match } from "../../types";
import type { SupabaseClient } from "../../db/supabase.client";
import {
  InvalidParameterError,
  LeagueNotFoundError,
  NotEnoughTeamsError,
  TooManyTeamsError,
  ScheduleAlreadyStartedError,
} from "./errors";
import { generateDoubleRoundRobin } from "./matchScheduler.service";

/**
 * Generates a double round-robin schedule for a league.
 *
 * @param leagueId - The UUID of the league to generate the schedule for
 * @param userId - The UUID of the user who owns the league
 * @param supabase - The Supabase client instance (with user session context)
 * @returns Promise resolving to the number of matches created
 * @throws {InvalidParameterError} If leagueId or userId are missing or invalid
 * @throws {LeagueNotFoundError} If the league does not exist or the user is not the owner
 * @throws {NotEnoughTeamsError} If the league has fewer than 4 teams
 * @throws {TooManyTeamsError} If the league has more than 30 teams
 * @throws {Error} If there is an unexpected error during database operations
 */
export async function generateLeagueSchedule(
  leagueId: string,
  userId: string,
  supabase: SupabaseClient
): Promise<number> {
  // Step 0: Validate required parameters
  if (!leagueId || typeof leagueId !== "string") {
    throw new InvalidParameterError("leagueId");
  }

  if (!userId || typeof userId !== "string") {
    throw new InvalidParameterError("userId");
  }

  // Step 1: Fetch the league and verify ownership
  const { data: league, error: leagueError } = await supabase
    .from("leagues")
    .select("id, start_date")
    .eq("id", leagueId)
    .eq("user_id", userId)
    .single();

  if (leagueError || !league) {
    throw new LeagueNotFoundError(leagueId);
  }

  // Step 2: Fetch all teams in the league
  const { data: teams, error: teamsError } = await supabase
    .from("teams")
    .select("id")
    .eq("league_id", leagueId)
    .order("id", { ascending: true });

  if (teamsError) {
    throw new Error("Failed to fetch teams from the database", {
      cause: teamsError,
    });
  }

  // Step 3: Validate minimum team count (at least 4 teams required)
  const teamCount = teams?.length ?? 0;
  if (teamCount < 4) {
    throw new NotEnoughTeamsError(teamCount);
  }
  if (teamCount > 30) {
    throw new TooManyTeamsError(teamCount);
  }

  // Step 3.5: Check if there are any finished matches
  const { data: finishedMatches, error: finishedMatchesError } = await supabase
    .from("matches")
    .select("id")
    .eq("league_id", leagueId)
    .eq("status", "FINISHED")
    .limit(1);

  if (finishedMatchesError) {
    throw new Error("Failed to check for finished matches", {
      cause: finishedMatchesError,
    });
  }

  if (finishedMatches && finishedMatches.length > 0) {
    throw new ScheduleAlreadyStartedError();
  }

  // Step 4: Generate match pairs using double round-robin algorithm
  const matchPairs = generateDoubleRoundRobin(teams.map((t) => t.id));

  // Step 5: Calculate scheduled dates using league's start_date
  const matches = assignScheduledDates(matchPairs, leagueId, league.start_date);

  // Step 6 & 7: Atomically delete old and insert new matches using a stored procedure
  if (matches.length === 0) {
    return 0;
  }

  // Convert matches to JSON format for the stored procedure
  const matchesJson = matches.map((match) => ({
    league_id: match.league_id,
    home_team_id: match.home_team_id,
    away_team_id: match.away_team_id,
    scheduled_at: match.scheduled_at,
  }));

  // Step 8: Call the stored procedure for atomic operation
  const { data, error: rpcError } = await supabase.rpc("generate_league_schedule", {
    p_league_id: leagueId,
    p_matches: matchesJson,
  });

  if (rpcError) {
    throw new Error("Failed to execute atomic schedule generation", {
      cause: rpcError,
    });
  }

  // Check the result from the stored procedure
  const result = data?.[0];
  if (!result?.success) {
    throw new Error(`Schedule generation failed: ${result?.error_message || "Unknown error"}`);
  }

  return result.matches_created ?? 0;
}

/**
 * Assigns scheduled dates to match pairs.
 *
 * Scheduling logic:
 * - If league has start_date, matches start on the same weekday at 18:00 UTC
 * - Smart scheduling: if generating after start_date, first match moves to next occurrence of same weekday
 * - Each subsequent match is scheduled 7 days later
 * - Legacy fallback: if no start_date, use next Saturday at 18:00 UTC
 * - This ensures all teams have sufficient recovery time between matches
 *
 * @param matchPairs - Array of match pairs from generateDoubleRoundRobin
 * @param leagueId - The UUID of the league
 * @param startDate - The league's start_date (ISO 8601 string) or null
 * @returns Array of Match objects ready for database insertion
 */
function assignScheduledDates(
  matchPairs: { homeTeamId: string; awayTeamId: string }[],
  leagueId: string,
  startDate: string | null
): Pick<Match, "league_id" | "home_team_id" | "away_team_id" | "scheduled_at" | "status">[] {
  const matches = matchPairs.map((pair, index) => {
    // Calculate scheduled date
    const scheduledDate = startDate
      ? getScheduledDateFromStartDate(startDate, index * 7)
      : getNextSaturdayAtTime(index * 7);

    return {
      league_id: leagueId,
      home_team_id: pair.homeTeamId,
      away_team_id: pair.awayTeamId,
      scheduled_at: scheduledDate.toISOString(),
      status: "SCHEDULED" as const,
    };
  });

  return matches;
}

/**
 * Calculates scheduled date based on league's start_date with smart scheduling.
 *
 * If we're generating the schedule after the start_date has passed,
 * the first match moves to the next occurrence of the same weekday.
 * For example, if start_date is Monday 2025-01-06 and we generate on
 * 2025-01-10, the first match will be Monday 2025-01-13 at 18:00 UTC.
 *
 * @param startDate - The league's start_date (ISO 8601 string)
 * @param daysOffset - Number of days to add (for scheduling subsequent matches)
 * @returns Date object for the scheduled match
 */
function getScheduledDateFromStartDate(startDate: string, daysOffset: number): Date {
  const start = new Date(startDate);
  const now = new Date();

  // If start_date is in the past, move to next occurrence of same weekday
  if (start < now) {
    const targetWeekday = start.getUTCDay();
    const currentWeekday = now.getUTCDay();

    // Calculate days until next occurrence of target weekday
    const daysUntilTarget =
      targetWeekday >= currentWeekday ? targetWeekday - currentWeekday : 7 - currentWeekday + targetWeekday;

    const nextOccurrence = new Date(now);
    nextOccurrence.setUTCDate(now.getUTCDate() + daysUntilTarget);
    nextOccurrence.setUTCHours(18, 0, 0, 0);

    // Add offset for subsequent matches
    nextOccurrence.setUTCDate(nextOccurrence.getUTCDate() + daysOffset);

    return nextOccurrence;
  }

  // Start date is in the future, use it directly
  const scheduledDate = new Date(start);
  scheduledDate.setUTCHours(18, 0, 0, 0);
  scheduledDate.setUTCDate(scheduledDate.getUTCDate() + daysOffset);

  return scheduledDate;
}

/**
 * Calculates the date of a Saturday at 18:00 UTC, offset by a given number of days.
 *
 * This helper function ensures that all matches are scheduled on Saturdays,
 * providing a consistent weekly schedule.
 *
 * @param daysOffset - Number of days to add (for scheduling subsequent matches)
 * @returns Date object representing Saturday at 18:00 UTC
 */
function getNextSaturdayAtTime(daysOffset: number): Date {
  const now = new Date();
  // Start with today and find the next Saturday (day 6 in JavaScript's 0-6 week)
  const currentDay = now.getUTCDay();
  // Days until Saturday (6 = Saturday in UTC)
  const daysUntilSaturday = (6 - currentDay + 7) % 7 || 7; // Always 1-7 days ahead

  const nextSaturday = new Date(now);
  nextSaturday.setUTCDate(nextSaturday.getUTCDate() + daysUntilSaturday);
  nextSaturday.setUTCHours(18, 0, 0, 0);

  // Add the offset (in weeks for this use case)
  nextSaturday.setUTCDate(nextSaturday.getUTCDate() + daysOffset);

  return nextSaturday;
}
