import { describe, it, expect } from "vitest";
import { sortStandings, calculateMatchPoints } from "./standings.service";
import type { StandingDto } from "@/types";

describe("standings.service", () => {
  describe("calculateMatchPoints", () => {
    /**
     * Test Case 1: Dominant wins (3:0, 3:1) should award 3 points
     */
    it("should award 3 points for dominant wins (3:0 or 3:1)", () => {
      // 3:0 - straight set victory
      expect(calculateMatchPoints(3, 0)).toBe(3);

      // 3:1 - convincing victory
      expect(calculateMatchPoints(3, 1)).toBe(3);
    });

    /**
     * Test Case 2: Close win (3:2) should award 2 points
     */
    it("should award 2 points for close wins (3:2)", () => {
      expect(calculateMatchPoints(3, 2)).toBe(2);
    });

    /**
     * Test Case 3: Close loss (2:3) should award 1 point
     */
    it("should award 1 point for close losses (2:3)", () => {
      expect(calculateMatchPoints(2, 3)).toBe(1);
    });

    /**
     * Test Case 4: Dominant losses (0:3, 1:3) should award 0 points
     */
    it("should award 0 points for dominant losses (0:3 or 1:3)", () => {
      // 0:3 - straight set loss
      expect(calculateMatchPoints(0, 3)).toBe(0);

      // 1:3 - convincing loss
      expect(calculateMatchPoints(1, 3)).toBe(0);
    });

    /**
     * Test Case 5: Invalid results should throw errors
     */
    it("should throw error for invalid match results", () => {
      // Too many total sets (6)
      expect(() => calculateMatchPoints(3, 3)).toThrow(
        "Invalid volleyball match result: 3:3. Total sets must be 3, 4, or 5."
      );

      // Too few total sets (2)
      expect(() => calculateMatchPoints(1, 1)).toThrow(
        "Invalid volleyball match result: 1:1. One team must win 3 sets."
      );

      // Negative sets
      expect(() => calculateMatchPoints(-1, 3)).toThrow(
        "Invalid volleyball match result: -1:3. Sets cannot be negative."
      );
      expect(() => calculateMatchPoints(3, -1)).toThrow(
        "Invalid volleyball match result: 3:-1. Sets cannot be negative."
      );

      // Neither team won (2:2)
      expect(() => calculateMatchPoints(2, 2)).toThrow(
        "Invalid volleyball match result: 2:2. One team must win 3 sets."
      );

      // Impossible result (4:0)
      expect(() => calculateMatchPoints(4, 0)).toThrow(
        "Invalid volleyball match result: 4:0. One team must win 3 sets."
      );
    });

    /**
     * Test Case 6: All valid volleyball match outcomes
     * Comprehensive test of all possible valid results
     */
    it("should correctly handle all valid volleyball match outcomes", () => {
      const validResults = [
        { setsWon: 3, setsLost: 0, expectedPoints: 3, description: "3:0 dominant win" },
        { setsWon: 3, setsLost: 1, expectedPoints: 3, description: "3:1 dominant win" },
        { setsWon: 3, setsLost: 2, expectedPoints: 2, description: "3:2 close win" },
        { setsWon: 2, setsLost: 3, expectedPoints: 1, description: "2:3 close loss" },
        { setsWon: 1, setsLost: 3, expectedPoints: 0, description: "1:3 dominant loss" },
        { setsWon: 0, setsLost: 3, expectedPoints: 0, description: "0:3 dominant loss" },
      ];

      validResults.forEach(({ setsWon, setsLost, expectedPoints, description }) => {
        expect(calculateMatchPoints(setsWon, setsLost), description).toBe(expectedPoints);
      });
    });
  });

  describe("sortStandings", () => {
    /**
     * Test Case 1: Sort by points (primary criterion)
     */
    it("should sort by points descending as primary criterion", () => {
      const standings: StandingDto[] = [
        {
          team_id: "team-1",
          team_name: "Team A",
          matches_played: 3,
          wins: 1,
          losses: 2,
          points: 5,
          sets_won: 5,
          sets_lost: 7,
        },
        {
          team_id: "team-2",
          team_name: "Team B",
          matches_played: 3,
          wins: 3,
          losses: 0,
          points: 9,
          sets_won: 9,
          sets_lost: 0,
        },
        {
          team_id: "team-3",
          team_name: "Team C",
          matches_played: 3,
          wins: 2,
          losses: 1,
          points: 7,
          sets_won: 7,
          sets_lost: 4,
        },
      ];

      const sorted = sortStandings(standings);

      expect(sorted[0].team_name).toBe("Team B"); // 9 points
      expect(sorted[1].team_name).toBe("Team C"); // 7 points
      expect(sorted[2].team_name).toBe("Team A"); // 5 points
    });

    /**
     * Test Case 2: Sort by set ratio when points are equal (secondary criterion)
     */
    it("should sort by set ratio descending when points are equal", () => {
      const standings: StandingDto[] = [
        {
          team_id: "team-1",
          team_name: "Team A",
          matches_played: 2,
          wins: 2,
          losses: 0,
          points: 6,
          sets_won: 6,
          sets_lost: 2, // Ratio: 3.0
        },
        {
          team_id: "team-2",
          team_name: "Team B",
          matches_played: 2,
          wins: 2,
          losses: 0,
          points: 6,
          sets_won: 6,
          sets_lost: 1, // Ratio: 6.0
        },
        {
          team_id: "team-3",
          team_name: "Team C",
          matches_played: 2,
          wins: 2,
          losses: 0,
          points: 6,
          sets_won: 6,
          sets_lost: 3, // Ratio: 2.0
        },
      ];

      const sorted = sortStandings(standings);

      expect(sorted[0].team_name).toBe("Team B"); // Ratio: 6.0
      expect(sorted[1].team_name).toBe("Team A"); // Ratio: 3.0
      expect(sorted[2].team_name).toBe("Team C"); // Ratio: 2.0
    });

    /**
     * Test Case 3: Sort by team name when points and ratio are equal (tertiary criterion)
     */
    it("should sort by team name alphabetically when points and ratio are equal", () => {
      const standings: StandingDto[] = [
        {
          team_id: "team-1",
          team_name: "Zebras",
          matches_played: 2,
          wins: 2,
          losses: 0,
          points: 6,
          sets_won: 6,
          sets_lost: 2,
        },
        {
          team_id: "team-2",
          team_name: "Alphas",
          matches_played: 2,
          wins: 2,
          losses: 0,
          points: 6,
          sets_won: 6,
          sets_lost: 2,
        },
        {
          team_id: "team-3",
          team_name: "Middles",
          matches_played: 2,
          wins: 2,
          losses: 0,
          points: 6,
          sets_won: 6,
          sets_lost: 2,
        },
      ];

      const sorted = sortStandings(standings);

      expect(sorted[0].team_name).toBe("Alphas");
      expect(sorted[1].team_name).toBe("Middles");
      expect(sorted[2].team_name).toBe("Zebras");
    });

    /**
     * Test Case 4: Handle teams with 0 sets lost (Infinity ratio)
     */
    it("should handle teams with 0 sets lost (Infinity ratio)", () => {
      const standings: StandingDto[] = [
        {
          team_id: "team-1",
          team_name: "Team A",
          matches_played: 2,
          wins: 2,
          losses: 0,
          points: 6,
          sets_won: 6,
          sets_lost: 0, // Ratio: Infinity
        },
        {
          team_id: "team-2",
          team_name: "Team B",
          matches_played: 2,
          wins: 2,
          losses: 0,
          points: 6,
          sets_won: 6,
          sets_lost: 1, // Ratio: 6.0
        },
      ];

      const sorted = sortStandings(standings);

      // Team with 0 sets lost should rank higher (Infinity > 6.0)
      expect(sorted[0].team_name).toBe("Team A");
      expect(sorted[1].team_name).toBe("Team B");
    });

    /**
     * Test Case 5: Handle multiple teams with 0 sets lost
     */
    it("should handle multiple teams with 0 sets lost and use team name as tiebreaker", () => {
      const standings: StandingDto[] = [
        {
          team_id: "team-1",
          team_name: "Zulu",
          matches_played: 1,
          wins: 1,
          losses: 0,
          points: 3,
          sets_won: 3,
          sets_lost: 0,
        },
        {
          team_id: "team-2",
          team_name: "Alpha",
          matches_played: 1,
          wins: 1,
          losses: 0,
          points: 3,
          sets_won: 3,
          sets_lost: 0,
        },
      ];

      const sorted = sortStandings(standings);

      // Both have same points and Infinity ratio, so alphabetical
      expect(sorted[0].team_name).toBe("Alpha");
      expect(sorted[1].team_name).toBe("Zulu");
    });

    /**
     * Test Case 6: Complex real-world scenario
     */
    it("should correctly sort a complex real-world standings table", () => {
      const standings: StandingDto[] = [
        {
          team_id: "team-1",
          team_name: "Hurricanes",
          matches_played: 5,
          wins: 3,
          losses: 2,
          points: 8, // 2 wins @ 3pts + 1 win @ 2pts
          sets_won: 11,
          sets_lost: 8,
        },
        {
          team_id: "team-2",
          team_name: "Titans",
          matches_played: 5,
          wins: 4,
          losses: 1,
          points: 11, // 3 wins @ 3pts + 1 win @ 2pts
          sets_won: 13,
          sets_lost: 5,
        },
        {
          team_id: "team-3",
          team_name: "Eagles",
          matches_played: 5,
          wins: 2,
          losses: 3,
          points: 8, // 2 wins @ 3pts + 1 close loss @ 1pt + 1 close loss @ 1pt
          sets_won: 10,
          sets_lost: 10,
        },
        {
          team_id: "team-4",
          team_name: "Phoenix",
          matches_played: 5,
          wins: 5,
          losses: 0,
          points: 15,
          sets_won: 15,
          sets_lost: 0,
        },
        {
          team_id: "team-5",
          team_name: "Dragons",
          matches_played: 5,
          wins: 1,
          losses: 4,
          points: 3,
          sets_won: 5,
          sets_lost: 13,
        },
      ];

      const sorted = sortStandings(standings);

      // Expected order:
      // 1. Phoenix - 15 points (best)
      // 2. Titans - 11 points
      // 3. Hurricanes - 8 points (ratio: 11/8 = 1.375)
      // 4. Eagles - 8 points (ratio: 10/10 = 1.0)
      // 5. Dragons - 3 points (worst)

      expect(sorted[0].team_name).toBe("Phoenix");
      expect(sorted[1].team_name).toBe("Titans");
      expect(sorted[2].team_name).toBe("Hurricanes"); // Better ratio than Eagles
      expect(sorted[3].team_name).toBe("Eagles");
      expect(sorted[4].team_name).toBe("Dragons");
    });

    /**
     * Test Case 7: Does not mutate original array
     */
    it("should not mutate the original array", () => {
      const standings: StandingDto[] = [
        {
          team_id: "team-1",
          team_name: "Team B",
          matches_played: 1,
          wins: 1,
          losses: 0,
          points: 3,
          sets_won: 3,
          sets_lost: 0,
        },
        {
          team_id: "team-2",
          team_name: "Team A",
          matches_played: 1,
          wins: 1,
          losses: 0,
          points: 3,
          sets_won: 3,
          sets_lost: 0,
        },
      ];

      const original = [...standings];
      sortStandings(standings);

      // Original array should remain unchanged
      expect(standings).toEqual(original);
    });

    /**
     * Test Case 8: Empty standings array
     */
    it("should handle empty standings array", () => {
      const standings: StandingDto[] = [];
      const sorted = sortStandings(standings);

      expect(sorted).toEqual([]);
    });

    /**
     * Test Case 9: Single team standings
     */
    it("should handle single team standings", () => {
      const standings: StandingDto[] = [
        {
          team_id: "team-1",
          team_name: "Solo Team",
          matches_played: 0,
          wins: 0,
          losses: 0,
          points: 0,
          sets_won: 0,
          sets_lost: 0,
        },
      ];

      const sorted = sortStandings(standings);

      expect(sorted).toHaveLength(1);
      expect(sorted[0].team_name).toBe("Solo Team");
    });

    /**
     * Test Case 10: Performance test with large dataset
     */
    it("should sort large standings arrays efficiently", () => {
      // Create 30 teams (max per PRD)
      const standings: StandingDto[] = Array.from({ length: 30 }, (_, i) => ({
        team_id: `team-${i}`,
        team_name: `Team ${String.fromCharCode(65 + (i % 26))}${Math.floor(i / 26)}`,
        matches_played: Math.floor(Math.random() * 29),
        wins: Math.floor(Math.random() * 20),
        losses: Math.floor(Math.random() * 10),
        points: Math.floor(Math.random() * 60),
        sets_won: Math.floor(Math.random() * 60),
        sets_lost: Math.floor(Math.random() * 40),
      }));

      const startTime = performance.now();
      const sorted = sortStandings(standings);
      const endTime = performance.now();
      const duration = endTime - startTime;

      // Should complete very quickly (< 5 seconds, but realistically < 10ms)
      expect(duration).toBeLessThan(100);
      expect(sorted).toHaveLength(30);

      // Verify sort is correct by checking first few teams have highest points
      for (let i = 0; i < sorted.length - 1; i++) {
        // Each team should have >= points than the next
        // (or same points with better ratio/name)
        expect(sorted[i].points).toBeGreaterThanOrEqual(sorted[i + 1].points);
      }
    });
  });
});
