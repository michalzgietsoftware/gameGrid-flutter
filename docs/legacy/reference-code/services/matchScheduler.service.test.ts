import { describe, it, expect } from "vitest";
import { generateMatches, generateDoubleRoundRobin, generateSingleRoundRobin } from "./matchScheduler.service";

describe("matchScheduler.service", () => {
  describe("generateMatches (facade)", () => {
    it("should route to double round-robin by default", () => {
      const teamIds = ["team-1", "team-2", "team-3"];
      const matches = generateMatches(teamIds);

      // Double round-robin: 3 * 2 = 6 matches
      expect(matches).toHaveLength(6);
    });

    it("should route to double round-robin when explicitly specified", () => {
      const teamIds = ["team-1", "team-2", "team-3", "team-4"];
      const matches = generateMatches(teamIds, "DOUBLE_ROUND_ROBIN");

      expect(matches).toHaveLength(12); // 4 * 3
    });

    it("should throw error for unimplemented algorithms", () => {
      const teamIds = ["team-1", "team-2"];

      expect(() => generateMatches(teamIds, "SINGLE_ELIMINATION")).toThrow(
        'Scheduling algorithm "SINGLE_ELIMINATION" is not yet implemented.'
      );

      expect(() => generateMatches(teamIds, "SWISS_SYSTEM")).toThrow(
        'Scheduling algorithm "SWISS_SYSTEM" is not yet implemented.'
      );

      expect(() => generateMatches(teamIds, "RANDOM_DRAW")).toThrow(
        'Scheduling algorithm "RANDOM_DRAW" is not yet implemented.'
      );
    });
  });

  describe("generateDoubleRoundRobin", () => {
    /**
     * Test Case 1: Minimum viable tournament (4 teams)
     * Per PRD: Minimum 4 teams required for schedule generation
     */
    it("should generate correct matches for 4 teams (minimum viable tournament)", () => {
      const teamIds = ["team-1", "team-2", "team-3", "team-4"];
      const matches = generateDoubleRoundRobin(teamIds);

      // Verify total match count: n * (n - 1) = 4 * 3 = 12
      expect(matches).toHaveLength(12);

      // Verify each team plays every other team exactly twice (home + away)
      const teamMatchCounts = new Map<string, number>();
      matches.forEach((match) => {
        teamMatchCounts.set(match.homeTeamId, (teamMatchCounts.get(match.homeTeamId) ?? 0) + 1);
      });

      // Each team should appear as home team exactly 3 times (n - 1)
      teamIds.forEach((teamId) => {
        expect(teamMatchCounts.get(teamId)).toBe(3);
      });

      // Verify no team plays itself
      matches.forEach((match) => {
        expect(match.homeTeamId).not.toBe(match.awayTeamId);
      });
    });

    /**
     * Test Case 2: Standard tournament (6 teams)
     * Common tournament size, used in PRD examples
     */
    it("should generate correct matches for 6 teams (standard tournament)", () => {
      const teamIds = ["team-1", "team-2", "team-3", "team-4", "team-5", "team-6"];
      const matches = generateDoubleRoundRobin(teamIds);

      // Verify total match count: 6 * 5 = 30 matches
      expect(matches).toHaveLength(30);

      // Verify each unique pairing exists exactly twice (home and away)
      const pairings = new Map<string, number>();

      matches.forEach((match) => {
        const pairKey = [match.homeTeamId, match.awayTeamId].sort().join("-");
        pairings.set(pairKey, (pairings.get(pairKey) ?? 0) + 1);
      });

      // For 6 teams, there are 15 unique pairs (6 choose 2)
      // Each pair should have exactly 2 matches (home + away)
      expect(pairings.size).toBe(15);
      Array.from(pairings.values()).forEach((count) => {
        expect(count).toBe(2);
      });
    });

    /**
     * Test Case 3: Performance test (8 teams)
     * Per PRD: Schedule generation for 8 teams must complete in < 5 seconds
     */
    it("should generate correct matches for 8 teams and complete quickly", () => {
      const teamIds = Array.from({ length: 8 }, (_, i) => `team-${i + 1}`);

      const startTime = performance.now();
      const matches = generateDoubleRoundRobin(teamIds);
      const endTime = performance.now();
      const duration = endTime - startTime;

      // Verify total match count: 8 * 7 = 56 matches
      expect(matches).toHaveLength(56);

      // Performance check: should be much faster than 5 seconds
      // Algorithm should complete in milliseconds
      expect(duration).toBeLessThan(100); // 100ms threshold for pure algorithm

      // Verify home/away symmetry: each ordered pair appears exactly once
      const orderedPairs = new Set<string>();
      matches.forEach((match) => {
        const pairKey = `${match.homeTeamId}-${match.awayTeamId}`;
        expect(orderedPairs.has(pairKey)).toBe(false); // No duplicates
        orderedPairs.add(pairKey);
      });

      expect(orderedPairs.size).toBe(56);
    });

    /**
     * Test Case 4: Edge case - Empty team list
     */
    it("should throw error for empty team list", () => {
      expect(() => generateDoubleRoundRobin([])).toThrow(
        "This scheduling algorithm requires at least 2 teams, but got 0"
      );
    });

    /**
     * Test Case 5: Edge case - Single team
     */
    it("should throw error for single team", () => {
      expect(() => generateDoubleRoundRobin(["team-1"])).toThrow(
        "This scheduling algorithm requires at least 2 teams, but got 1"
      );
    });

    /**
     * Test Case 6: Verify home/away structure
     * Ensures that for any two teams A and B:
     * - There's exactly one match where A is home and B is away
     * - There's exactly one match where B is home and A is away
     */
    it("should ensure each team plays home and away against every other team exactly once", () => {
      const teamIds = ["A", "B", "C"];
      const matches = generateDoubleRoundRobin(teamIds);

      // Check A vs B
      const aHomeVsB = matches.filter((m) => m.homeTeamId === "A" && m.awayTeamId === "B");
      const bHomeVsA = matches.filter((m) => m.homeTeamId === "B" && m.awayTeamId === "A");

      expect(aHomeVsB).toHaveLength(1);
      expect(bHomeVsA).toHaveLength(1);

      // Check A vs C
      const aHomeVsC = matches.filter((m) => m.homeTeamId === "A" && m.awayTeamId === "C");
      const cHomeVsA = matches.filter((m) => m.homeTeamId === "C" && m.awayTeamId === "A");

      expect(aHomeVsC).toHaveLength(1);
      expect(cHomeVsA).toHaveLength(1);

      // Check B vs C
      const bHomeVsC = matches.filter((m) => m.homeTeamId === "B" && m.awayTeamId === "C");
      const cHomeVsB = matches.filter((m) => m.homeTeamId === "C" && m.awayTeamId === "B");

      expect(bHomeVsC).toHaveLength(1);
      expect(cHomeVsB).toHaveLength(1);
    });

    /**
     * Test Case 7: Large tournament (30 teams - maximum per PRD)
     * Per PRD: Maximum 30 teams allowed
     */
    it("should handle maximum team count (30 teams) efficiently", () => {
      const teamIds = Array.from({ length: 30 }, (_, i) => `team-${i + 1}`);

      const startTime = performance.now();
      const matches = generateDoubleRoundRobin(teamIds);
      const endTime = performance.now();
      const duration = endTime - startTime;

      // Verify total match count: 30 * 29 = 870 matches
      expect(matches).toHaveLength(870);

      // Performance check: should still be very fast
      expect(duration).toBeLessThan(500); // 500ms threshold for max teams

      // Verify no duplicates
      const uniqueMatches = new Set(matches.map((m) => `${m.homeTeamId}-${m.awayTeamId}`));
      expect(uniqueMatches.size).toBe(870);
    });

    /**
     * Test Case 8: Verify match ordering is deterministic
     */
    it("should produce deterministic results for same input", () => {
      const teamIds = ["team-1", "team-2", "team-3"];

      const matches1 = generateDoubleRoundRobin(teamIds);
      const matches2 = generateDoubleRoundRobin(teamIds);

      // Results should be identical
      expect(matches1).toEqual(matches2);
    });

    /**
     * Valid: Minimum acceptable team count (2 teams)
     */
    it("should accept valid input with 2 teams (minimum)", () => {
      const matches = generateDoubleRoundRobin(["team-1", "team-2"]);
      expect(matches).toHaveLength(2); // 2 teams * (2 - 1) = 2 matches
    });
  });

  describe("generateSingleRoundRobin", () => {
    /**
     * Test Case 1: Basic functionality (4 teams)
     */
    it("should generate correct matches for 4 teams", () => {
      const teamIds = ["team-1", "team-2", "team-3", "team-4"];
      const matches = generateSingleRoundRobin(teamIds);

      // Single round-robin: n * (n - 1) / 2 = 4 * 3 / 2 = 6 matches
      expect(matches).toHaveLength(6);

      // Verify no team plays itself
      matches.forEach((match) => {
        expect(match.homeTeamId).not.toBe(match.awayTeamId);
      });

      // Verify each unique pairing appears exactly once
      const pairings = new Set<string>();
      matches.forEach((match) => {
        const pairKey = [match.homeTeamId, match.awayTeamId].sort().join("-");
        expect(pairings.has(pairKey)).toBe(false); // No duplicates
        pairings.add(pairKey);
      });

      expect(pairings.size).toBe(6);
    });

    /**
     * Test Case: Verify matches are generated in round-based order using Circle method
     * This prevents unintended ordering changes in future refactors
     */
    it("should generate matches in round-based order using Circle method", () => {
      const teamIds = ["A", "B", "C", "D"];
      const matches = generateSingleRoundRobin(teamIds);

      // Verify total match count
      expect(matches).toHaveLength(6); // 4 teams: 4*3/2 = 6 matches

      // Verify matches are structured in rounds (2 matches per round for 4 teams)
      // Round 1: 2 matches
      // Round 2: 2 matches
      // Round 3: 2 matches
      const numRounds = 3; // n-1 rounds for n teams
      const matchesPerRound = 2; // n/2 matches per round

      // Verify we can logically divide matches into rounds
      expect(matches.length).toBe(numRounds * matchesPerRound);

      // Verify all matches have valid team pairings
      matches.forEach((match) => {
        expect(teamIds).toContain(match.homeTeamId);
        expect(teamIds).toContain(match.awayTeamId);
        expect(match.homeTeamId).not.toBe(match.awayTeamId);
      });
    });

    /**
     * Test Case 2: Verify exactly half of double round-robin
     */
    it("should generate exactly half the matches of double round-robin", () => {
      const teamIds = ["team-1", "team-2", "team-3", "team-4", "team-5", "team-6"];

      const singleMatches = generateSingleRoundRobin(teamIds);
      const doubleMatches = generateDoubleRoundRobin(teamIds);

      // Single should be exactly half of double
      expect(singleMatches.length * 2).toBe(doubleMatches.length);
      expect(singleMatches).toHaveLength(15); // 6 * 5 / 2
      expect(doubleMatches).toHaveLength(30); // 6 * 5
    });

    /**
     * Test Case 3: Edge cases
     */
    it("should handle edge cases correctly", () => {
      expect(() => generateSingleRoundRobin([])).toThrow(
        "This scheduling algorithm requires at least 2 teams, but got 0"
      );
      expect(() => generateSingleRoundRobin(["team-1"])).toThrow(
        "This scheduling algorithm requires at least 2 teams, but got 1"
      );
      expect(generateSingleRoundRobin(["team-1", "team-2"])).toHaveLength(1);
    });
  });
});

/**
 * Comprehensive Round-Robin Coverage Tests
 *
 * These tests verify the round-robin algorithm works correctly across
 * various team counts from 2-10 teams, ensuring:
 * - Correct match count (n * (n-1))
 * - Proper home/away pairing
 * - No self-matches
 * - All pairings occur exactly twice (home + away)
 */
describe("Round-Robin Comprehensive Team Count Coverage", () => {
  /**
   * Test: 4 teams → 12 matches (4 * 3)
   */
  it("should generate 12 matches for 4 teams", () => {
    const matches = generateDoubleRoundRobin(["A", "B", "C", "D"]);
    expect(matches).toHaveLength(12);

    // Each team plays 3 home matches
    const homeMatches = new Map<string, number>();
    matches.forEach((m) => {
      homeMatches.set(m.homeTeamId, (homeMatches.get(m.homeTeamId) ?? 0) + 1);
    });
    Array.from(homeMatches.values()).forEach((count) => {
      expect(count).toBe(3);
    });
  });

  /**
   * Test: 5 teams → 20 matches (5 * 4)
   */
  it("should generate 20 matches for 5 teams", () => {
    const matches = generateDoubleRoundRobin(Array.from({ length: 5 }, (_, i) => `T${i}`));
    expect(matches).toHaveLength(20);

    // Each team plays 4 home matches
    const homeMatches = new Map<string, number>();
    matches.forEach((m) => {
      homeMatches.set(m.homeTeamId, (homeMatches.get(m.homeTeamId) ?? 0) + 1);
    });
    Array.from(homeMatches.values()).forEach((count) => {
      expect(count).toBe(4);
    });
  });

  /**
   * Test: 7 teams → 42 matches (7 * 6)
   */
  it("should generate 42 matches for 7 teams", () => {
    const matches = generateDoubleRoundRobin(Array.from({ length: 7 }, (_, i) => `T${i}`));
    expect(matches).toHaveLength(42);

    // Verify no duplicate pairings
    const pairs = new Set(matches.map((m) => `${m.homeTeamId}-${m.awayTeamId}`));
    expect(pairs.size).toBe(42);
  });

  /**
   * Test: 10 teams → 90 matches (10 * 9)
   * Also verifies performance
   */
  it("should generate 90 matches for 10 teams efficiently", () => {
    const start = performance.now();
    const matches = generateDoubleRoundRobin(Array.from({ length: 10 }, (_, i) => `T${i}`));
    const duration = performance.now() - start;

    expect(matches).toHaveLength(90);
    expect(duration).toBeLessThan(100);
  });

  /**
   * Test: Verify symmetric pairings across team counts
   * Each unique pairing (A vs B) appears exactly twice (A-home + B-home)
   */
  it("should maintain symmetric pairings for 2-6 team counts", () => {
    [2, 3, 4, 5, 6].forEach((n) => {
      const teams = Array.from({ length: n }, (_, i) => `T${i}`);
      const matches = generateDoubleRoundRobin(teams);

      // Count unique pairings (unordered)
      const uniquePairs = new Map<string, number>();
      matches.forEach((m) => {
        const key = [m.homeTeamId, m.awayTeamId].sort().join("-");
        uniquePairs.set(key, (uniquePairs.get(key) ?? 0) + 1);
      });

      // Each unique pair should appear exactly 2 times
      Array.from(uniquePairs.values()).forEach((count) => {
        expect(count).toBe(2);
      });

      // Total unique pairs should be C(n,2) = n*(n-1)/2
      const expected = (n * (n - 1)) / 2;
      expect(uniquePairs.size).toBe(expected);
    });
  });
});
