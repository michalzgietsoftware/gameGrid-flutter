import type { CreateLeagueCommand, League, LeagueDto, LeaguesGroupedResponseDto, StandingDto } from "../../types.ts";
import type { SupabaseClient } from "../../db/supabase.client.ts";
import { FeatureDisabledError, LeagueNotFoundError, LeagueStateError } from "./errors";
import { isFeatureEnabled } from "@/features/flags";

/**
 * Creates a new league in the database.
 *
 * This function inserts a new league record with the provided data and user ID.
 * The audit fields (created_by, updated_by) are automatically populated by the
 * database trigger.
 *
 * @param command - The league data to create (name and season_name)
 * @param userId - The ID of the user creating the league
 * @param supabase - The Supabase client instance (with user session context)
 * @returns Promise resolving to the newly created League entity
 * @throws Error if the database operation fails
 *
 * @example
 * ```typescript
 * const newLeague = await createLeague(
 *   { name: "Premier League", season_name: "2025/2026" },
 *   "user-uuid",
 *   supabaseClient
 * );
 * ```
 */
export async function createLeague(
  command: CreateLeagueCommand,
  userId: string,
  supabase: SupabaseClient
): Promise<League> {
  // Insert the new league record with the provided data and user ID
  // Note: We pass userId for created_by and updated_by to satisfy TypeScript types.
  // The database trigger will also set these values, but this ensures type safety.
  const { data, error } = await supabase
    .from("leagues")
    .insert({
      name: command.name,
      season_name: command.season_name,
      start_date: command.start_date,
      is_public: command.is_public ?? false,
      user_id: userId,
      created_by: userId,
      updated_by: userId,
    })
    .select()
    .single();

  // Handle database errors
  if (error) {
    throw error;
  }

  // Handle unexpected null data (should not happen with .single())
  if (!data) {
    throw new Error("Failed to create league: no data returned");
  }

  return data;
}

/**
 * Verifies that a league exists and belongs to the specified user.
 *
 * This is a reusable helper function for authorization checks across team operations.
 * It ensures that the user has ownership of the league before allowing any modifications.
 *
 * @param leagueId - The UUID of the league to verify
 * @param userId - The UUID of the user to verify ownership against
 * @param supabase - The Supabase client instance (with user session context)
 * @returns Promise that resolves if verification succeeds
 * @throws {LeagueNotFoundError} If the league does not exist or the user is not the owner
 * @throws {Error} If there is an unexpected error during the database operation
 *
 * @example
 * ```typescript
 * await verifyLeagueOwnership("league-uuid", "user-uuid", supabaseInstance);
 * // If this doesn't throw, the user owns the league
 * ```
 */
export async function verifyLeagueOwnership(leagueId: string, userId: string, supabase: SupabaseClient): Promise<void> {
  const { data: league, error } = await supabase
    .from("leagues")
    .select("id")
    .eq("id", leagueId)
    .eq("user_id", userId)
    .single();

  if (error || !league) {
    throw new LeagueNotFoundError();
  }
}

/**
 * Query parameters for fetching leagues.
 */
export interface GetLeaguesParams {
  page: number;
  page_size: number;
  sort_by: "name" | "created_at";
  order: "asc" | "desc";
}

/**
 * Result object for getLeaguesForUser.
 */
export interface GetLeaguesResult {
  data: LeagueDto[];
  total: number;
}

/**
 * Fetches leagues grouped by status for a specific user.
 * Excludes archived leagues. Returns leagues organized by PLANNED, STARTED, and FINISHED status.
 *
 * @param userId - The ID of the user whose leagues to fetch
 * @param supabase - The Supabase client instance (with user session context)
 * @returns Promise resolving to an object with leagues grouped by status
 * @throws Error if the database operation fails
 *
 * @example
 * ```typescript
 * const grouped = await getLeaguesGroupedByStatus("user-uuid", supabaseClient);
 * // grouped.planned contains PLANNED leagues
 * // grouped.started contains STARTED leagues
 * // grouped.finished contains FINISHED leagues
 * ```
 */
export async function getLeaguesGroupedByStatus(
  userId: string,
  supabase: SupabaseClient
): Promise<LeaguesGroupedResponseDto> {
  // Fetch all non-archived leagues for the user
  // Select fields needed for LeagueDto
  const { data, error } = await supabase
    .from("leagues")
    .select("id, name, season_name, created_at, status, start_date, is_public")
    .eq("user_id", userId)
    .is("archived_at", null)
    .order("created_at", { ascending: false });

  // Handle database errors
  if (error) {
    throw error;
  }

  // Handle unexpected null data
  if (!data) {
    throw new Error("Failed to fetch leagues: no data returned");
  }

  // Group leagues by status
  const grouped: LeaguesGroupedResponseDto = {
    planned: data.filter((league) => league.status === "PLANNED"),
    started: data.filter((league) => league.status === "STARTED"),
    finished: data.filter((league) => league.status === "FINISHED"),
  };

  return grouped;
}

/**
 * Fetches a paginated list of leagues for a specific user.
 *
 * This function retrieves leagues belonging to the specified user with support
 * for pagination and sorting. It only selects the fields needed for the LeagueDto.
 *
 * @deprecated Use getLeaguesGroupedByStatus instead for better UI organization
 *
 * @param userId - The ID of the user whose leagues to fetch
 * @param params - Pagination and sorting parameters
 * @param supabase - The Supabase client instance (with user session context)
 * @returns Promise resolving to an object containing the league data and total count
 * @throws Error if the database operation fails
 *
 * @example
 * ```typescript
 * const result = await getLeaguesForUser("user-uuid", {
 *   page: 1,
 *   page_size: 20,
 *   sort_by: "created_at",
 *   order: "desc"
 * }, supabaseClient);
 * // result.data contains LeagueDto[]
 * // result.total contains the total number of leagues
 * ```
 */
export async function getLeaguesForUser(
  userId: string,
  params: GetLeaguesParams,
  supabase: SupabaseClient
): Promise<GetLeaguesResult> {
  const { page, page_size, sort_by, order } = params;

  // Calculate range for pagination (Supabase uses 0-based indexing)
  const from = (page - 1) * page_size;
  const to = from + page_size - 1;

  // Build the query to fetch leagues
  // Select only the fields needed for LeagueDto
  const query = supabase
    .from("leagues")
    .select("id, name, season_name, created_at, status, start_date, is_public", { count: "exact" })
    .eq("user_id", userId)
    .is("archived_at", null)
    .order(sort_by, { ascending: order === "asc" })
    .range(from, to);

  // Execute the query
  const { data, error, count } = await query;

  // Handle database errors
  if (error) {
    throw error;
  }

  // Handle unexpected null data
  if (!data) {
    throw new Error("Failed to fetch leagues: no data returned");
  }

  return {
    data,
    total: count ?? 0,
  };
}

/**
 * Fetches a single league by its ID for a specific user.
 *
 * This function retrieves a full league entity, ensuring that the league
 * belongs to the specified user.
 *
 * @param leagueId - The UUID of the league to fetch
 * @param userId - The UUID of the user who is expected to own the league
 * @param supabase - The Supabase client instance (with user session context)
 * @returns Promise resolving to the League entity
 * @throws {LeagueNotFoundError} if the league does not exist or is not owned by the user
 *
 * @example
 * ```typescript
 * const league = await getLeagueById("league-uuid", "user-uuid", supabaseInstance);
 * console.log(league.name);
 * ```
 */
export async function getLeagueById(leagueId: string, userId: string, supabase: SupabaseClient): Promise<League> {
  const { data: league, error } = await supabase
    .from("leagues")
    .select("*")
    .eq("id", leagueId)
    .eq("user_id", userId)
    .single();

  if (error || !league) {
    // This will catch both "PGRST116" (PostgREST 0 rows) and network errors
    throw new LeagueNotFoundError(leagueId);
  }

  return league;
}

/**
 * Checks if teams can be modified in a league based on its status.
 * Teams can only be added/removed/edited when the league is in PLANNED status.
 *
 * @param league - The league entity to check
 * @returns True if teams can be modified, false otherwise
 *
 * @example
 * ```typescript
 * const league = await getLeagueById("league-uuid", "user-uuid", supabase);
 * if (canModifyTeams(league)) {
 *   await addTeam(...);
 * } else {
 *   throw new LeagueStateError("Cannot modify teams in a STARTED or FINISHED league");
 * }
 * ```
 */
export function canModifyTeams(league: League): boolean {
  // If lifecycle feature is disabled, allow modifications (backward compatibility)
  if (!isFeatureEnabled("league.lifecycle")) {
    return true;
  }

  return league.status === "PLANNED";
}

/**
 * Checks if a league can be deleted based on its status.
 * Only PLANNED leagues can be hard-deleted. STARTED or FINISHED leagues must be archived instead.
 *
 * @param league - The league entity to check
 * @returns True if the league can be deleted, false if it should be archived instead
 *
 * @example
 * ```typescript
 * const league = await getLeagueById("league-uuid", "user-uuid", supabase);
 * if (canDeleteLeague(league)) {
 *   await deleteLeague(...);
 * } else {
 *   await archiveLeague(...);
 * }
 * ```
 */
export function canDeleteLeague(league: League): boolean {
  // If lifecycle feature is disabled, allow deletion (backward compatibility)
  if (!isFeatureEnabled("league.lifecycle")) {
    return true;
  }

  return league.status === "PLANNED";
}

/**
 * Archives a league by setting the archived_at timestamp.
 * This is a soft delete for STARTED or FINISHED leagues.
 * Archived leagues are hidden from the main dashboard but data is preserved.
 *
 * @param leagueId - The UUID of the league to archive
 * @param userId - The UUID of the user who owns the league (for authorization)
 * @param supabase - The Supabase client instance (with user session context)
 * @returns Promise that resolves when the league has been archived
 * @throws {LeagueNotFoundError} If the league does not exist or is not owned by the user
 * @throws {LeagueStateError} If attempting to archive a PLANNED league (should use delete instead)
 * @throws {Error} If there is an unexpected error during the database operation
 *
 * @example
 * ```typescript
 * await archiveLeague("league-uuid", "user-uuid", supabaseClient);
 * // League is now archived (soft deleted)
 * ```
 */
export async function archiveLeague(leagueId: string, userId: string, supabase: SupabaseClient): Promise<void> {
  // Step 1: Fetch league to check status
  const league = await getLeagueById(leagueId, userId, supabase);

  // Step 2: Validate that league is not PLANNED (should use delete instead)
  if (league.status === "PLANNED") {
    throw new LeagueStateError("Cannot archive a PLANNED league. Use delete instead.");
  }

  // Step 3: Set archived_at timestamp
  const { error } = await supabase
    .from("leagues")
    .update({ archived_at: new Date().toISOString() })
    .eq("id", leagueId)
    .eq("user_id", userId);

  if (error) {
    throw new Error(`Failed to archive league: ${error.message}`, { cause: error });
  }
}

/**
 * Deletes a league and all its related data (teams, matches).
 *
 * This function removes a league from the database. Due to ON DELETE CASCADE
 * foreign key constraints, this will also automatically delete:
 * - All teams in the league
 * - All matches in the league
 * - All standings (as they are views based on matches)
 *
 * IMPORTANT: Only PLANNED leagues can be deleted. STARTED or FINISHED leagues must be archived.
 *
 * @param leagueId - The UUID of the league to delete
 * @param userId - The UUID of the user who owns the league (for authorization)
 * @param supabase - The Supabase client instance (with user session context)
 * @returns Promise that resolves when the league has been deleted
 * @throws {FeatureDisabledError} If the delete feature is disabled
 * @throws {LeagueNotFoundError} If the league does not exist or is not owned by the user
 * @throws {LeagueStateError} If the league is STARTED or FINISHED (should use archive instead)
 * @throws {Error} If there is an unexpected error during the database operation
 *
 * @example
 * ```typescript
 * await deleteLeague("league-uuid", "user-uuid", supabaseClient);
 * // League and all related data have been deleted
 * ```
 */
export async function deleteLeague(leagueId: string, userId: string, supabase: SupabaseClient): Promise<void> {
  // Step 0: Check if the feature is enabled
  if (!isFeatureEnabled("league.deleteLeague")) {
    throw new FeatureDisabledError("league.deleteLeague");
  }

  // Step 1: Fetch league to check status
  const league = await getLeagueById(leagueId, userId, supabase);

  // Step 2: Validate that league can be deleted (only PLANNED leagues)
  if (!canDeleteLeague(league)) {
    throw new LeagueStateError(
      "Cannot delete a STARTED or FINISHED league. Use archive instead to preserve match history."
    );
  }

  // Step 3: Delete the league (CASCADE will remove teams, matches, etc.)
  const { error } = await supabase.from("leagues").delete().eq("id", leagueId).eq("user_id", userId);

  if (error) {
    throw new Error(`Failed to delete league: ${error.message}`, { cause: error });
  }
}

/**
 * Retrieves league standings (rankings) for a specific league.
 *
 * @param leagueId - The UUID of the league whose standings to retrieve
 * @param userId - The UUID of the user requesting the standings (for authorization)
 * @param supabase - The Supabase client instance (with user session context)
 * @returns Promise resolving to an array of StandingDto objects sorted by standings
 * @throws {LeagueNotFoundError} If the league does not exist or the user does not have access
 * @throws {Error} If there is an unexpected error during the database operation
 */
export async function getLeagueStandings(
  leagueId: string,
  userId: string,
  supabase: SupabaseClient
): Promise<StandingDto[]> {
  // Step 1: Verify that the league exists and belongs to the user
  await verifyLeagueOwnership(leagueId, userId, supabase);

  // Step 2: Query the league_standings view for the specified league
  const { data: standings, error } = await supabase
    .from("league_standings")
    .select("team_id, matches_played, wins, losses, points, sets_won, sets_lost")
    .eq("league_id", leagueId);

  // Step 3: Handle database errors
  if (error) {
    throw error;
  }

  // Step 4: Handle case where no standings are found
  if (!standings || standings.length === 0) {
    return [];
  }

  // Step 5: Fetch team names for all teams in standings
  const teamIds = standings.map((s) => s.team_id).filter((id): id is string => id !== null);

  if (teamIds.length === 0) {
    return [];
  }

  const { data: teams, error: teamsError } = await supabase.from("teams").select("id, name").in("id", teamIds);

  if (teamsError) {
    throw teamsError;
  }

  if (!teams) {
    return [];
  }

  // Create a map of team_id -> team_name for fast lookup
  const teamNameMap = new Map<string, string>();
  teams.forEach((team) => {
    teamNameMap.set(team.id, team.name);
  });

  // Step 6: Map database results to StandingDto format
  const standingDtos: StandingDto[] = standings
    .filter((standing): standing is typeof standing & { team_id: string } => standing.team_id !== null)
    .map((standing) => ({
      team_id: standing.team_id,
      team_name: teamNameMap.get(standing.team_id) ?? "Unknown Team",
      matches_played: standing.matches_played ?? 0,
      wins: standing.wins ?? 0,
      losses: standing.losses ?? 0,
      points: standing.points ?? 0,
      sets_won: standing.sets_won ?? 0,
      sets_lost: standing.sets_lost ?? 0,
    }));

  // Step 7: Sort by volleyball standings rules
  standingDtos.sort((a, b) => {
    // Primary sort: Points (descending)
    if (a.points !== b.points) {
      return b.points - a.points;
    }

    // Secondary sort: Set ratio (descending)
    const ratioA = a.sets_lost === 0 ? (a.sets_won > 0 ? Infinity : 0) : a.sets_won / a.sets_lost;
    const ratioB = b.sets_lost === 0 ? (b.sets_won > 0 ? Infinity : 0) : b.sets_won / b.sets_lost;

    if (ratioA !== ratioB) {
      return ratioB - ratioA;
    }

    // Tertiary sort: Team name (ascending)
    return a.team_name.localeCompare(b.team_name);
  });

  return standingDtos;
}
