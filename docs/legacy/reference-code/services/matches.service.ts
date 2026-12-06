import type {
  MatchDto,
  AddMatchResultCommand,
  MatchResultDto,
  SetScores,
  MatchDetailDto,
  MatchQRData,
} from "../../types";
import type { SupabaseClient } from "../../db/supabase.client";
import { MatchStatus } from "../../types";
import { verifyLeagueOwnership } from "./leagues.service";
import { MatchNotFoundError } from "./errors";
import type { Json } from "../../db/database.types";

/**
 * Interface representing the raw result from the Supabase query for matches.
 * This is used for mapping database results to MatchDto objects.
 */
interface MatchQueryResult {
  id: string;
  scheduled_at: string;
  status: MatchStatus;
  home_score: number | null;
  away_score: number | null;
  set_scores: Json | null;
  home_team: { id: string; name: string; logo_url: string | null };
  away_team: { id: string; name: string; logo_url: string | null };
}

/**
 * Retrieves all matches for a specific league with optional status filtering.
 *
 * This function fetches matches that belong to a league owned by the specified user.
 * It performs authorization checks to ensure only the league owner can access matches.
 * Team information (home_team and away_team) is nested within each match DTO.
 *
 * @param leagueId - The UUID of the league whose matches to retrieve.
 * @param userId - The UUID of the user performing the action (must own the league).
 * @param status - Optional status filter ('SCHEDULED' or 'FINISHED'). If not provided, returns all matches.
 * @param supabase - The Supabase client instance (with user session context)
 * @returns A promise that resolves to an array of MatchDto objects with nested team information.
 * @throws {LeagueNotFoundError} If the league does not exist or the user is not the owner.
 * @throws {Error} If there is an unexpected error during the database operations.
 *
 * @example
 * ```typescript
 * const matches = await getMatchesByLeagueId('league-uuid', 'user-uuid', MatchStatus.SCHEDULED);
 * console.log(matches);
 * // Output: [
 * //   {
 * //     id: 'match-uuid',
 * //     scheduled_at: '2025-11-01T18:00:00Z',
 * //     status: 'SCHEDULED',
 * //     home_team: { id: 'team1-uuid', name: 'Team Alpha' },
 * //     away_team: { id: 'team2-uuid', name: 'Team Bravo' },
 * //     home_score: null,
 * //     away_score: null
 * //   }
 * // ]
 * ```
 */
export async function getMatchesByLeagueId(
  leagueId: string,
  userId: string,
  supabase: SupabaseClient,
  status?: MatchStatus
): Promise<MatchDto[]> {
  // Step 1: Verify league ownership first
  await verifyLeagueOwnership(leagueId, userId, supabase);

  // Step 2: Build the base query (no need for league JOIN since ownership is already verified)
  let query = supabase
    .from("matches")
    .select(
      `
      id,
      scheduled_at,
      status,
      home_score,
      away_score,
      set_scores,
      home_team:home_team_id(id, name, logo_url),
      away_team:away_team_id(id, name, logo_url)
    `
    )
    .eq("league_id", leagueId);

  // Step 3: Apply optional status filter if provided
  if (status) {
    query = query.eq("status", status);
  }

  // Step 4: Order results by scheduled_at for consistent ordering
  query = query.order("scheduled_at", { ascending: true });

  // Step 5: Execute the query
  const { data, error } = await query;

  if (error) {
    throw new Error("Failed to fetch matches from the database.", { cause: error });
  }

  // Step 6: Map raw database results to MatchDto[] format
  // League ownership is already verified, so empty data just means no matches yet
  const matchesData = (data ?? []) as unknown as MatchQueryResult[];
  const matches: MatchDto[] = matchesData.map((row) => ({
    id: row.id,
    scheduled_at: row.scheduled_at,
    status: row.status,
    home_score: row.home_score,
    away_score: row.away_score,
    set_scores: row.set_scores ? (row.set_scores as unknown as SetScores) : null,
    home_team: row.home_team,
    away_team: row.away_team,
  }));

  return matches;
}

/**
 * Validates that set scores are consistent with the final match result.
 * Checks that:
 * 1. Set wins by each team match the final scores
 * 2. Each set follows volleyball rules (25+ points, 2+ point lead for winner)
 * 3. No set has tied scores (not allowed in volleyball)
 *
 * @param setScores - The set-by-set scores to validate
 * @param homeScore - The final home team score (0-3)
 * @param awayScore - The final away team score (0-3)
 * @returns true if set scores are valid and consistent with final scores, false otherwise
 *
 * @example
 * ```typescript
 * const valid = validateSetScores(
 *   { sets: [{ home: 25, away: 23 }, { home: 25, away: 22 }, { home: 24, away: 26 }, { home: 25, away: 20 }] },
 *   3,
 *   1
 * );
 * // Returns: true
 * ```
 */
export function validateSetScores(setScores: SetScores, homeScore: number, awayScore: number): boolean {
  const sets = setScores.sets;

  // Validate: 3-5 sets required
  if (sets.length < 3 || sets.length > 5) {
    return false;
  }

  let homeWins = 0;
  let awayWins = 0;

  for (const [i, set] of sets.entries()) {
    const homeSetScore = set.home;
    const awaySetScore = set.away;
    const isFifthSet = i === 4;
    const winThreshold = isFifthSet ? 15 : 25;

    // Check: Scores cannot be equal (volleyball rule)
    if (homeSetScore === awaySetScore) {
      return false;
    }

    // Check: Winner must reach threshold with 2+ point lead
    if (homeSetScore > awaySetScore) {
      if (homeSetScore < winThreshold || homeSetScore - awaySetScore < 2) {
        return false;
      }
      homeWins++;
    } else {
      if (awaySetScore < winThreshold || awaySetScore - homeSetScore < 2) {
        return false;
      }
      awayWins++;
    }
  }

  // Check: Set wins must match final scores
  return homeWins === homeScore && awayWins === awayScore;
}

/**
 * Updates a match result with home and away scores, and optionally detailed set scores.
 * Marks the match as FINISHED.
 *
 * This function updates a specific match with the provided scores and changes its status to FINISHED.
 * It performs authorization checks to ensure the user owns the league containing the match.
 * When set_scores are provided, they are validated for consistency with final scores.
 *
 * @param leagueId - The UUID of the league containing the match.
 * @param matchId - The UUID of the match to update.
 * @param command - The AddMatchResultCommand containing home_score, away_score, and optional set_scores.
 * @param userId - The UUID of the user performing the action (must own the league).
 * @param supabase - The Supabase client instance (with user session context)
 * @returns A promise that resolves to a MatchResultDto with the updated match data.
 * @throws {LeagueNotFoundError} If the league does not exist or the user is not the owner.
 * @throws {MatchNotFoundError} If the match does not exist or does not belong to the league.
 * @throws {Error} If set_scores are provided but inconsistent with final scores, or if database operation fails.
 *
 * @example
 * ```typescript
 * // Simple result (backward compatible)
 * const result = await updateMatchResult(
 *   'league-uuid',
 *   'match-uuid',
 *   { home_score: 3, away_score: 1 },
 *   'user-uuid'
 * );
 *
 * // Detailed result with set scores
 * const detailed = await updateMatchResult(
 *   'league-uuid',
 *   'match-uuid',
 *   {
 *     home_score: 3,
 *     away_score: 1,
 *     set_scores: {
 *       sets: [
 *         { home: 25, away: 23 },
 *         { home: 25, away: 22 },
 *         { home: 24, away: 26 },
 *         { home: 25, away: 20 }
 *       ]
 *     }
 *   },
 *   'user-uuid'
 * );
 * ```
 */
export async function updateMatchResult(
  leagueId: string,
  matchId: string,
  command: AddMatchResultCommand,
  userId: string,
  supabase: SupabaseClient
): Promise<MatchResultDto> {
  // Step 1: Verify league ownership
  await verifyLeagueOwnership(leagueId, userId, supabase);

  // Step 2: Verify that the match belongs to the league
  const { data: match, error: fetchError } = await supabase
    .from("matches")
    .select("id, league_id, status")
    .eq("id", matchId)
    .eq("league_id", leagueId)
    .single();

  if (fetchError || !match) {
    throw new MatchNotFoundError(`Match with ID ${matchId} not found in league ${leagueId}.`);
  }

  // Step 3: Validate set scores if provided
  if (command.set_scores) {
    const isValid = validateSetScores(command.set_scores, command.home_score ?? 0, command.away_score ?? 0);
    if (!isValid) {
      throw new Error(
        `Invalid set scores: set wins do not match final scores (${command.home_score}:${command.away_score}).`
      );
    }
  }

  // Step 4: Update the match with the new scores and optional set_scores, mark as FINISHED
  const updatePayload: Record<string, unknown> = {
    home_score: command.home_score,
    away_score: command.away_score,
    status: MatchStatus.FINISHED,
  };

  // Include set_scores in update if provided
  if (command.set_scores) {
    updatePayload.set_scores = command.set_scores;
  }

  const { data: updatedMatch, error: updateError } = await supabase
    .from("matches")
    .update(updatePayload)
    .eq("id", matchId)
    .select("id, status, home_score, away_score, set_scores")
    .single();

  if (updateError || !updatedMatch) {
    throw new Error("Failed to update match result in the database.", { cause: updateError });
  }

  // Step 5: Map to MatchResultDto and return
  const resultDto: MatchResultDto = {
    id: updatedMatch.id,
    status: updatedMatch.status as MatchStatus,
    home_score: updatedMatch.home_score,
    away_score: updatedMatch.away_score,
    set_scores: updatedMatch.set_scores as SetScores | null | undefined,
  };

  return resultDto;
}

/**
 * Retrieves a single match by ID with full details including league context and team information.
 * This is a public endpoint - no authentication required, but respects league visibility settings.
 *
 * @param matchId - The UUID of the match to retrieve.
 * @param supabase - The Supabase client instance
 * @returns A promise that resolves to a MatchDetailDto with full match context.
 * @throws {MatchNotFoundError} If the match does not exist.
 * @throws {Error} If there is an unexpected error during the database operations.
 *
 * @example
 * ```typescript
 * const matchDetail = await getMatchById('match-uuid', supabase);
 * console.log(matchDetail.league.name); // "Premier League"
 * console.log(matchDetail.qr_code_data); // { league_uuid: "...", match_uuid: "...", teams: {...} }
 * ```
 */
export async function getMatchById(matchId: string, supabase: SupabaseClient): Promise<MatchDetailDto> {
  // TODO: Future enhancement for v0.3.0+
  // When leagues can be private, this public endpoint should first verify
  // that the league associated with this match is marked as 'is_public = true'.
  // This will require adding an 'is_public' column to the 'leagues' table
  // and updating the RLS policies to allow 'anon' role to only select public leagues.

  // Query match with league and team details
  const { data, error } = await supabase
    .from("matches")
    .select(
      `
      id,
      scheduled_at,
      status,
      home_score,
      away_score,
      set_scores,
      home_team:home_team_id(id, name, logo_url),
      away_team:away_team_id(id, name, logo_url),
      league:league_id(id, name, season_name, user_id, is_public)
    `
    )
    .eq("id", matchId)
    .single();

  if (error || !data) {
    throw new MatchNotFoundError(`Match with ID ${matchId} not found.`);
  }

  // Type assertion for nested data
  const matchData = data as unknown as {
    id: string;
    scheduled_at: string;
    status: MatchStatus;
    home_score: number | null;
    away_score: number | null;
    set_scores: Json | null;
    home_team: { id: string; name: string; logo_url: string | null };
    away_team: { id: string; name: string; logo_url: string | null };
    league: { id: string; name: string; season_name: string; user_id: string; is_public: boolean };
  };

  // Construct QR code data
  const qrCodeData: MatchQRData = {
    league_uuid: matchData.league.id,
    match_uuid: matchData.id,
    teams: {
      home_team_id: matchData.home_team.id,
      away_team_id: matchData.away_team.id,
    },
  };

  // Construct and return MatchDetailDto
  const matchDetailDto: MatchDetailDto = {
    id: matchData.id,
    scheduled_at: matchData.scheduled_at,
    status: matchData.status,
    home_score: matchData.home_score,
    away_score: matchData.away_score,
    set_scores: matchData.set_scores ? (matchData.set_scores as unknown as SetScores) : null,
    home_team: matchData.home_team,
    away_team: matchData.away_team,
    league: matchData.league,
    qr_code_data: qrCodeData,
  };

  return matchDetailDto;
}
