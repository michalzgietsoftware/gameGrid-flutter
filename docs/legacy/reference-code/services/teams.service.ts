import type { AddTeamCommand, Team, UpdateTeamCommand } from "../../types";
import type { SupabaseClient } from "../../db/supabase.client";
import { TeamAlreadyExistsError, TeamNotFoundError, LeagueStateError } from "./errors";
import { verifyLeagueOwnership, getLeagueById, canModifyTeams } from "./leagues.service";

/**
 * Adds a new team to a specified league, ensuring the user owns the league.
 *
 * @param command - The command object containing the team's data.
 * @param leagueId - The UUID of the league to add the team to.
 * @param userId - The UUID of the user performing the action.
 * @param supabase - The Supabase client instance (with user session context)
 * @returns A promise that resolves to the newly created team entity.
 * @throws {LeagueNotFoundError} If the league does not exist or the user is not the owner.
 * @throws {LeagueStateError} If the league is STARTED or FINISHED (teams cannot be modified).
 * @throws {TeamAlreadyExistsError} If a team with the same name already exists in the league.
 * @throws {Error} If there is an unexpected error during the database operations.
 */
export async function addTeamToLeague(
  command: AddTeamCommand,
  leagueId: string,
  userId: string,
  supabase: SupabaseClient
): Promise<Team> {
  // Step 1: Verify league existence and ownership, and check if teams can be modified
  const league = await getLeagueById(leagueId, userId, supabase);

  if (!canModifyTeams(league)) {
    throw new LeagueStateError("Cannot add teams to a STARTED or FINISHED league.");
  }

  // Step 2: Check if a team with the same name already exists in this league.
  const { data: existingTeam, error: checkError } = await supabase
    .from("teams")
    .select("id")
    .eq("league_id", leagueId)
    .eq("name", command.name)
    .maybeSingle();

  if (checkError) {
    throw new Error("Failed to check for existing team.", { cause: checkError });
  }

  if (existingTeam) {
    throw new TeamAlreadyExistsError(command.name);
  }

  // Step 3: Insert the new team into the database.
  const { data: newTeam, error: insertError } = await supabase
    .from("teams")
    .insert({
      league_id: leagueId,
      name: command.name,
      logo_url: command.logo_url ?? null,
    })
    .select()
    .single();

  if (insertError) {
    // Generic database error
    throw new Error("Failed to create team in the database.", { cause: insertError });
  }

  return newTeam;
}

/**
 * Retrieves all teams belonging to a specific league.
 *
 * @param leagueId - The UUID of the league whose teams to retrieve.
 * @param userId - The UUID of the user performing the action.
 * @param supabase - The Supabase client instance (with user session context)
 * @returns A promise that resolves to an array of team entities.
 * @throws {LeagueNotFoundError} If the league does not exist or the user is not the owner.
 * @throws {Error} If there is an unexpected error during the database operations.
 */
export async function getTeamsInLeague(leagueId: string, userId: string, supabase: SupabaseClient): Promise<Team[]> {
  // Step 1: Verify league ownership
  await verifyLeagueOwnership(leagueId, userId, supabase);

  // Step 2: Fetch all teams for this league
  const { data: teams, error } = await supabase
    .from("teams")
    .select("*")
    .eq("league_id", leagueId)
    .order("name", { ascending: true });

  if (error) {
    throw new Error("Failed to fetch teams from the database.", { cause: error });
  }

  // Return the teams array (can be empty if no teams exist yet)
  return teams ?? [];
}

/**
 * Updates an existing team's details (name and/or logo_url).
 *
 * @param teamId - The UUID of the team to update.
 * @param command - The update command containing optional name and logo_url fields.
 * @param userId - The UUID of the user performing the action.
 * @param supabase - The Supabase client instance (with user session context)
 * @returns A promise that resolves to the updated team entity.
 * @throws {TeamNotFoundError} If the team does not exist or the user does not have access.
 * @throws {LeagueStateError} If the league is STARTED or FINISHED (teams cannot be modified).
 * @throws {TeamAlreadyExistsError} If the new name conflicts with another team in the same league.
 * @throws {Error} If there is an unexpected error during the database operations.
 */
export async function updateTeam(
  teamId: string,
  command: UpdateTeamCommand,
  userId: string,
  supabase: SupabaseClient
): Promise<Team> {
  // Step 1: Fetch the team with league ownership information using JOIN
  const { data: teamWithLeague, error: fetchError } = await supabase
    .from("teams")
    .select("*, leagues!inner(user_id, status)")
    .eq("id", teamId)
    .single();

  if (fetchError || !teamWithLeague) {
    throw new TeamNotFoundError();
  }

  // Step 2: Verify ownership - check if the league's user_id matches the requesting user
  const leagueData = teamWithLeague.leagues as unknown as { user_id: string; status: string };
  if (leagueData.user_id !== userId) {
    throw new TeamNotFoundError();
  }

  // Step 3: Check if teams can be modified in this league
  const league = await getLeagueById(teamWithLeague.league_id, userId, supabase);
  if (!canModifyTeams(league)) {
    throw new LeagueStateError("Cannot update teams in a STARTED or FINISHED league.");
  }

  // Step 4: If name is being updated, check for duplicates in the same league
  if (command.name && command.name !== teamWithLeague.name) {
    const { data: existingTeam, error: checkError } = await supabase
      .from("teams")
      .select("id")
      .eq("league_id", teamWithLeague.league_id)
      .eq("name", command.name)
      .neq("id", teamId)
      .maybeSingle();

    if (checkError) {
      throw new Error("Failed to check for existing team.", { cause: checkError });
    }

    if (existingTeam) {
      throw new TeamAlreadyExistsError(command.name);
    }
  }

  // Step 5: Build the update object with only provided fields
  const updateData: Partial<Pick<Team, "name" | "logo_url">> = {};
  if (command.name !== undefined) {
    updateData.name = command.name;
  }
  if (command.logo_url !== undefined) {
    updateData.logo_url = command.logo_url;
  }

  // Step 6: Update the team in the database
  const { data: updatedTeam, error: updateError } = await supabase
    .from("teams")
    .update(updateData)
    .eq("id", teamId)
    .select()
    .single();

  if (updateError) {
    throw new Error("Failed to update team in the database.", { cause: updateError });
  }

  if (!updatedTeam) {
    throw new Error("Failed to update team: no data returned");
  }

  return updatedTeam;
}

/**
 * Deletes a team by anonymizing its data instead of physically removing it.
 *
 * @param teamId - The UUID of the team to delete (anonymize).
 * @param userId - The UUID of the user performing the action.
 * @param supabase - The Supabase client instance (with user session context)
 * @returns A promise that resolves when the team has been anonymized.
 * @throws {TeamNotFoundError} If the team does not exist or the user does not have access.
 * @throws {LeagueStateError} If the league is STARTED or FINISHED (teams cannot be modified).
 * @throws {Error} If there is an unexpected error during the database operations.
 */
export async function deleteTeam(teamId: string, userId: string, supabase: SupabaseClient): Promise<void> {
  // Step 1: Fetch the team with league ownership information using JOIN
  const { data: teamWithLeague, error: fetchError } = await supabase
    .from("teams")
    .select("*, leagues!inner(user_id, status)")
    .eq("id", teamId)
    .single();

  if (fetchError || !teamWithLeague) {
    throw new TeamNotFoundError();
  }

  // Step 2: Verify ownership - check if the league's user_id matches the requesting user
  const leagueData = teamWithLeague.leagues as unknown as { user_id: string; status: string };
  if (leagueData.user_id !== userId) {
    throw new TeamNotFoundError();
  }

  // Step 3: Check if teams can be modified in this league
  const league = await getLeagueById(teamWithLeague.league_id, userId, supabase);
  if (!canModifyTeams(league)) {
    throw new LeagueStateError("Cannot delete teams in a STARTED or FINISHED league.");
  }

  // Step 4: Anonymize the team instead of deleting it
  const anonymizedName = `[Deleted Team] ${teamWithLeague.name}`;

  const { error: updateError } = await supabase
    .from("teams")
    .update({
      name: anonymizedName,
      logo_url: null,
    })
    .eq("id", teamId);

  if (updateError) {
    throw new Error("Failed to anonymize team in the database.", { cause: updateError });
  }
}
