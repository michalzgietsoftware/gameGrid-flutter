/**
 * Match Scheduling Service
 *
 * Provides various tournament scheduling algorithms for generating match pairings.
 * Each algorithm takes a list of team IDs and returns match pairs.
 *
 * Supported Algorithms:
 * - Double Round-Robin: Each team plays every other team twice (home + away)
 * - [Future] Single Round-Robin: Each team plays every other team once
 * - [Future] Single Elimination Bracket: Traditional knockout tournament
 * - [Future] Swiss System: Pairs teams with similar records
 * - [Future] Random Draw: Randomized match pairings
 */

export interface MatchPair {
  homeTeamId: string;
  awayTeamId: string;
}

export type SchedulingAlgorithm =
  | "DOUBLE_ROUND_ROBIN"
  | "SINGLE_ROUND_ROBIN" // Future
  | "SINGLE_ELIMINATION" // Future
  | "SWISS_SYSTEM" // Future
  | "RANDOM_DRAW"; // Future

/**
 * Generates match pairs using the specified scheduling algorithm.
 *
 * @param teamIds - Array of team IDs to schedule matches for
 * @param algorithm - The scheduling algorithm to use
 * @returns Array of match pairs
 * @throws {Error} If algorithm is not implemented
 *
 * @example
 * ```typescript
 * const matches = generateMatches(
 *   ["team-1", "team-2", "team-3"],
 *   "DOUBLE_ROUND_ROBIN"
 * );
 * // Returns 6 matches (3 * 2)
 * ```
 */
export function generateMatches(teamIds: string[], algorithm: SchedulingAlgorithm = "DOUBLE_ROUND_ROBIN"): MatchPair[] {
  switch (algorithm) {
    case "DOUBLE_ROUND_ROBIN":
      return generateDoubleRoundRobin(teamIds);

    case "SINGLE_ROUND_ROBIN":
    case "SINGLE_ELIMINATION":
    case "SWISS_SYSTEM":
    case "RANDOM_DRAW":
      throw new Error(`Scheduling algorithm "${algorithm}" is not yet implemented.`);

    default:
      throw new Error(`Unknown scheduling algorithm: ${algorithm}`);
  }
}

/**
 * Generates all match pairs for a double round-robin tournament.
 *
 * In a double round-robin, each team plays every other team twice:
 * once as the home team and once as the away team.
 *
 * Algorithm:
 * - For n teams, there are n * (n - 1) total matches
 * - Example: 6 teams = 30 matches (6 * 5)
 *
 * @param teamIds - Array of team IDs to generate matches for
 * @returns Array of match pairs
 * @throws {Error} If teamIds array has fewer than 2 teams
 *
 * @example
 * ```typescript
 * const pairs = generateDoubleRoundRobin(["team-1", "team-2", "team-3"]);
 * // Returns [
 * //   { homeTeamId: "team-1", awayTeamId: "team-2" },
 * //   { homeTeamId: "team-1", awayTeamId: "team-3" },
 * //   { homeTeamId: "team-2", awayTeamId: "team-1" },
 * //   { homeTeamId: "team-2", awayTeamId: "team-3" },
 * //   { homeTeamId: "team-3", awayTeamId: "team-1" },
 * //   { homeTeamId: "team-3", awayTeamId: "team-2" },
 * // ]
 * ```
 */
export function generateDoubleRoundRobin(teamIds: string[]): MatchPair[] {
  validateTeamIds(teamIds, 2);

  const singleRoundMatches = generateRoundRobinMatches(teamIds);

  const secondLegMatches = singleRoundMatches.map(({ homeTeamId, awayTeamId }) => ({
    homeTeamId: awayTeamId,
    awayTeamId: homeTeamId,
  }));

  return [...singleRoundMatches, ...secondLegMatches];
}

/**
 * Generates all match pairs for a single round-robin tournament.
 *
 * In a single round-robin, each team plays every other team exactly once.
 * Home/away designation is arbitrary (uses simple pairing order).
 *
 * Algorithm:
 * - For n teams, there are n * (n - 1) / 2 total matches
 * - Example: 6 teams = 15 matches
 *
 * @param teamIds - Array of team IDs to generate matches for
 * @returns Array of match pairs
 *
 * @example
 * ```typescript
 * const pairs = generateSingleRoundRobin(["team-1", "team-2", "team-3"]);
 * // Returns 3 matches (each unique pairing once)
 * ```
 */
export function generateSingleRoundRobin(teamIds: string[]): MatchPair[] {
  validateTeamIds(teamIds, 2);
  return generateRoundRobinMatches(teamIds);
}

/**
 * Validates the team IDs array.
 * @param teamIds - Array of team IDs
 * @param minTeams - Minimum number of teams required
 * @throws {Error} If validation fails
 */
function validateTeamIds(teamIds: string[], minTeams: number): void {
  if (!Array.isArray(teamIds)) {
    throw new Error("teamIds must be an array");
  }

  if (teamIds.length < minTeams) {
    throw new Error(`This scheduling algorithm requires at least ${minTeams} teams, but got ${teamIds.length}`);
  }

  if (teamIds.some((id) => !id || typeof id !== "string")) {
    throw new Error("All team IDs must be non-empty strings");
  }
}

/**
 * Generates matches for a single round-robin tournament using the Circle method.
 * The generated matches are ordered by rounds.
 *
 * Circle Method Algorithm:
 * - Teams are arranged in a circle with one fixed position
 * - Each round pairs: first↔last, second↔second-to-last, etc.
 * - After each round, teams rotate clockwise (except the first position)
 * - This ensures balanced scheduling and fair home/away distribution
 *
 * @param teamIds - The teams to schedule.
 * @returns A flat array of match pairs, ordered by round.
 */
function generateRoundRobinMatches(teamIds: string[]): MatchPair[] {
  const teams: (string | null)[] = [...teamIds];
  // If odd number of teams, add a "bye" team to make it even
  // The bye ensures teams get rest rounds in odd-numbered tournaments
  if (teams.length % 2 !== 0) {
    teams.push(null);
  }

  const numTeams = teams.length;
  const numRounds = numTeams - 1; // For n teams, need n-1 rounds
  const matchesPerRound = numTeams / 2; // Each round has n/2 simultaneous matches
  const rounds: MatchPair[][] = [];

  for (let round = 0; round < numRounds; round++) {
    const roundMatches: MatchPair[] = [];

    // Pair teams: first with last, second with second-to-last, etc.
    // Example with [A,B,C,D]: pairs are (A,D) and (B,C)
    for (let i = 0; i < matchesPerRound; i++) {
      const home = teams[i];
      const away = teams[numTeams - 1 - i];

      // Add match only if neither team is a "bye"
      if (home !== null && away !== null) {
        // To balance home/away games, alternate who is home in odd/even rounds
        // Even rounds: away team plays at home
        // Odd rounds: home team plays at home
        if (round % 2 === 0) {
          roundMatches.push({ homeTeamId: away, awayTeamId: home });
        } else {
          roundMatches.push({ homeTeamId: home, awayTeamId: away });
        }
      }
    }
    rounds.push(roundMatches);

    // Circle Method Rotation:
    // 1. Keep the first team (position 0) fixed
    // 2. Remove the last team
    // 3. Insert it at position 1 (right after the fixed team)
    // 4. This rotates all other teams clockwise
    //
    // Example rotation: [A, B, C, D] → [A, D, B, C] → [A, C, D, B]
    //   Round 1: A-D, B-C
    //   Round 2: A-C, D-B  (after D moves to position 1)
    //   Round 3: A-B, C-D  (after C moves to position 1)
    const lastTeam = teams.pop();
    if (lastTeam !== undefined) {
      teams.splice(1, 0, lastTeam);
    }
  }

  // Flatten the rounds into a single list of matches
  return rounds.flat();
}

// Future implementations:

/**
 * Generates match pairs for a single-elimination bracket.
 *
 * [NOT YET IMPLEMENTED]
 *
 * Requirements:
 * - Team count must be power of 2 (4, 8, 16, 32, etc.)
 * - Generates log2(n) rounds
 * - Seeds determine initial pairings
 *
 * @param teamIds - Array of team IDs (must be power of 2)
 * @param seeding - Optional seeding order
 * @returns Array of match pairs for first round
 * @throws {Error} Not yet implemented
 */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
export function generateSingleEliminationBracket(teamIds: string[], seeding?: number[]): MatchPair[] {
  throw new Error("Single elimination bracket scheduling is not yet implemented.");
}

/**
 * Generates match pairs for a Swiss-system tournament.
 *
 * [NOT YET IMPLEMENTED]
 *
 * In Swiss system:
 * - Teams with similar records are paired together
 * - No elimination; fixed number of rounds
 * - Typically used in chess, esports
 *
 * @param teamIds - Array of team IDs
 * @param currentStandings - Current win/loss records
 * @param round - Current round number
 * @returns Array of match pairs for current round
 * @throws {Error} Not yet implemented
 */
export function generateSwissSystemRound(): MatchPair[] {
  throw new Error("Swiss system scheduling is not yet implemented.");
}

/**
 * Generates random match pairs.
 *
 * [NOT YET IMPLEMENTED]
 *
 * Useful for:
 * - Friendly tournaments
 * - Practice matches
 * - Quick exhibition games
 *
 * @param teamIds - Array of team IDs
 * @param matchCount - Number of matches to generate
 * @param allowDuplicates - Whether same pairing can occur multiple times
 * @returns Array of random match pairs
 * @throws {Error} Not yet implemented
 */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
export function generateRandomDraw(teamIds: string[], matchCount: number, allowDuplicates = false): MatchPair[] {
  throw new Error("Random draw scheduling is not yet implemented.");
}
