import type { StandingDto } from "@/types";

/**
 * Sorts standings according to volleyball league rules.
 *
 * Sorting criteria (in order of priority):
 * 1. Points (descending) - Higher points rank higher
 * 2. Set ratio (descending) - sets_won / sets_lost, higher is better
 * 3. Team name (ascending) - Alphabetical tiebreaker
 *
 * Special case: Teams with 0 sets lost have Infinity ratio
 *
 * @param standings - Array of standing data to sort
 * @returns Sorted array (does not mutate original)
 *
 * @example
 * ```typescript
 * const sorted = sortStandings([
 *   { team_name: "Team A", points: 10, sets_won: 15, sets_lost: 5 },
 *   { team_name: "Team B", points: 10, sets_won: 12, sets_lost: 6 },
 * ]);
 * // Team A ranks higher (better set ratio: 3.0 vs 2.0)
 * ```
 */
export function sortStandings(standings: StandingDto[]): StandingDto[] {
  // Create a copy to avoid mutation
  const sorted = [...standings];

  sorted.sort((a, b) => {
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

  return sorted;
}

/**
 * Calculates points for a match result according to volleyball scoring rules.
 *
 * Scoring Rules:
 * - Win 3:0 or 3:1 → 3 points
 * - Win 3:2 → 2 points
 * - Loss 2:3 → 1 point
 * - Loss 0:3 or 1:3 → 0 points
 *
 * @param setsWon - Number of sets won by the team
 * @param setsLost - Number of sets lost by the team
 * @returns Points earned (0-3)
 *
 * @example
 * ```typescript
 * calculateMatchPoints(3, 0); // 3 (dominant win)
 * calculateMatchPoints(3, 2); // 2 (close win)
 * calculateMatchPoints(2, 3); // 1 (close loss)
 * calculateMatchPoints(0, 3); // 0 (dominant loss)
 * ```
 */
export function calculateMatchPoints(setsWon: number, setsLost: number): number {
  // Validate match result
  if (setsWon < 0 || setsLost < 0) {
    throw new Error(`Invalid volleyball match result: ${setsWon}:${setsLost}. Sets cannot be negative.`);
  }

  // Only one team can win (must have 3 sets)
  if (setsWon !== 3 && setsLost !== 3) {
    throw new Error(`Invalid volleyball match result: ${setsWon}:${setsLost}. One team must win 3 sets.`);
  }

  const totalSets = setsWon + setsLost;

  if (totalSets < 3 || totalSets > 5) {
    throw new Error(`Invalid volleyball match result: ${setsWon}:${setsLost}. Total sets must be 3, 4, or 5.`);
  }

  // Winner gets points based on dominance
  if (setsWon === 3) {
    // Win 3:0 or 3:1 → 3 points (dominant)
    if (setsLost <= 1) {
      return 3;
    }
    // Win 3:2 → 2 points (close)
    return 2;
  }

  // Loser gets points based on competitiveness
  if (setsLost === 3) {
    // Loss 2:3 → 1 point (competitive)
    if (setsWon === 2) {
      return 1;
    }
    // Loss 0:3 or 1:3 → 0 points (dominated)
    return 0;
  }

  // Should never reach here due to validation above
  return 0;
}
