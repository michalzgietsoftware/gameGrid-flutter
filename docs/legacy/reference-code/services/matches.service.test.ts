import { describe, it, expect, vi, beforeEach } from "vitest";
import { validateSetScores, updateMatchResult, getMatchesByLeagueId, getMatchById } from "./matches.service";
import { MatchNotFoundError } from "./errors";
import type { SupabaseClient } from "../../db/supabase.client";
import type { SetScores, AddMatchResultCommand } from "../../types";
import { MatchStatus } from "../../types";

// Mock the leagues.service module at the top level
vi.mock("./leagues.service", () => ({
  verifyLeagueOwnership: vi.fn(),
}));

const { verifyLeagueOwnership } = await import("./leagues.service");

/**
 * Unit tests for matches.service functions
 *
 * Tests cover:
 * 1. validateSetScores() - all validation rules for set-by-set scores
 * 2. updateMatchResult() - with and without set_scores
 * 3. getMatchesByLeagueId() - verify set_scores are returned
 */

describe("matches.service", () => {
  describe("validateSetScores", () => {
    /**
     * Test Case 1: Valid set scores for 3:0 result (home team sweep)
     */
    it("should validate correct 3:0 set scores (home sweep)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 20 },
          { home: 25, away: 21 },
          { home: 25, away: 22 },
        ],
      };

      expect(validateSetScores(setScores, 3, 0)).toBe(true);
    });

    /**
     * Test Case 2: Valid set scores for 3:1 result (home team dominant win)
     */
    it("should validate correct 3:1 set scores (home dominant win)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 },
          { home: 25, away: 22 },
          { home: 24, away: 26 },
          { home: 25, away: 20 },
        ],
      };

      expect(validateSetScores(setScores, 3, 1)).toBe(true);
    });

    /**
     * Test Case 3: Valid set scores for 3:2 result (home team close win)
     */
    it("should validate correct 3:2 set scores (home close win)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 },
          { home: 22, away: 25 },
          { home: 25, away: 20 },
          { home: 18, away: 25 },
          { home: 25, away: 23 }, // 5th set with 25+ points
        ],
      };

      expect(validateSetScores(setScores, 3, 2)).toBe(true);
    });

    /**
     * Test Case 4: Valid set scores for 2:3 result (away team close win)
     */
    it("should validate correct 2:3 set scores (away close win)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 },
          { home: 22, away: 25 },
          { home: 25, away: 20 },
          { home: 18, away: 25 },
          { home: 25, away: 27 }, // 5th set with 25+ points (current implementation)
        ],
      };

      expect(validateSetScores(setScores, 2, 3)).toBe(true);
    });

    /**
     * Test Case 5: Valid set scores for 1:3 result (away team dominant)
     */
    it("should validate correct 1:3 set scores (away dominant win)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 20, away: 25 },
          { home: 25, away: 22 },
          { home: 21, away: 25 },
          { home: 19, away: 25 },
        ],
      };

      expect(validateSetScores(setScores, 1, 3)).toBe(true);
    });

    /**
     * Test Case 6: Valid set scores for 0:3 result (away team sweep)
     */
    it("should validate correct 0:3 set scores (away sweep)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 20, away: 25 },
          { home: 21, away: 25 },
          { home: 19, away: 25 },
        ],
      };

      expect(validateSetScores(setScores, 0, 3)).toBe(true);
    });

    /**
     * Test Case 7: Invalid - too few sets (2 sets)
     */
    it("should reject set scores with too few sets (< 3)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 },
          { home: 25, away: 22 },
        ],
      };

      expect(validateSetScores(setScores, 3, 0)).toBe(false);
    });

    /**
     * Test Case 8: Invalid - too many sets (6 sets)
     */
    it("should reject set scores with too many sets (> 5)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 },
          { home: 25, away: 22 },
          { home: 24, away: 26 },
          { home: 25, away: 20 },
          { home: 22, away: 25 },
          { home: 15, away: 13 },
        ],
      };

      expect(validateSetScores(setScores, 3, 3)).toBe(false);
    });

    /**
     * Test Case 9: Invalid - set wins don't match final score
     * Sets show home winning 3 sets, but final score is 2:3
     */
    it("should reject if set wins don't match final scores", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 },
          { home: 25, away: 22 },
          { home: 25, away: 20 },
        ],
      };

      // Claim home won 2:3, but sets show home won 3:0
      expect(validateSetScores(setScores, 2, 3)).toBe(false);
    });

    /**
     * Test Case 10: Invalid - home team score too low in winning set
     * Home wins but only has 24 points (needs 25+)
     */
    it("should reject if home team set winner has < 25 points", () => {
      const setScores: SetScores = {
        sets: [
          { home: 24, away: 23 }, // Home didn't reach 25
          { home: 25, away: 22 },
          { home: 25, away: 20 },
        ],
      };

      expect(validateSetScores(setScores, 3, 0)).toBe(false);
    });

    /**
     * Test Case 11: Invalid - away team score too low in winning set
     * Away wins but only has 24 points (needs 25+)
     */
    it("should reject if away team set winner has < 25 points", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 24 }, // Away didn't reach 25
          { home: 25, away: 22 },
          { home: 25, away: 20 },
        ],
      };

      expect(validateSetScores(setScores, 3, 0)).toBe(false);
    });

    /**
     * Test Case 12: Invalid - set winner doesn't have 2+ point lead
     * Home reaches 25 but only has 1 point lead
     */
    it("should reject if set winner has less than 2 point lead", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 24 }, // 1 point lead (needs 2+)
          { home: 25, away: 22 },
          { home: 25, away: 20 },
        ],
      };

      expect(validateSetScores(setScores, 3, 0)).toBe(false);
    });

    /**
     * Test Case 13: Invalid - tied scores in a set
     * Volleyball never allows tied sets
     */
    it("should reject if any set has tied scores", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 25 }, // Tied set not allowed
          { home: 25, away: 22 },
          { home: 25, away: 20 },
        ],
      };

      expect(validateSetScores(setScores, 3, 0)).toBe(false);
    });

    /**
     * Test Case 14: Invalid - set with 0 points
     * Valid in volleyball (team can lose without scoring), but check consistency
     */
    it("should handle set with 0 points for losing team (valid)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 0 }, // Valid - away team scored 0
          { home: 25, away: 0 },
          { home: 25, away: 0 },
        ],
      };

      expect(validateSetScores(setScores, 3, 0)).toBe(true);
    });

    /**
     * Test Case 15: Valid - 5th set with 25+ points
     * Current implementation requires 25+ points for all sets
     * (Volleyball tiebreak rule with 15 points is not yet implemented)
     */
    it("should validate 5th set with 25+ points (current implementation)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 },
          { home: 22, away: 25 },
          { home: 25, away: 20 },
          { home: 18, away: 25 },
          { home: 25, away: 23 }, // 5th set: home won with 25 points, 2 point lead
        ],
      };

      expect(validateSetScores(setScores, 3, 2)).toBe(true);
    });

    /**
     * Test Case 16: Invalid - 5th set with insufficient lead
     * 5th set with only 1 point lead (needs 2+)
     */
    it("should reject 5th set with < 2 point lead", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 },
          { home: 22, away: 25 },
          { home: 25, away: 20 },
          { home: 18, away: 25 },
          { home: 25, away: 24 }, // Only 1 point lead (needs 2+)
        ],
      };

      expect(validateSetScores(setScores, 3, 2)).toBe(false);
    });

    /**
     * Test Case 17: Valid edge case - minimum winning score
     * Home wins with minimum valid score (25:23)
     */
    it("should validate minimum winning set score (25:23)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 }, // Minimum valid lead
          { home: 25, away: 23 },
          { home: 25, away: 23 },
        ],
      };

      expect(validateSetScores(setScores, 3, 0)).toBe(true);
    });

    /**
     * Test Case 18: Valid - high-scoring sets
     * Sets with points above 30 (extended play)
     */
    it("should validate high-scoring extended sets (e.g., 30:28)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 30, away: 28 }, // Extended set
          { home: 25, away: 23 },
          { home: 25, away: 22 },
        ],
      };

      expect(validateSetScores(setScores, 3, 0)).toBe(true);
    });

    /**
     * Test Case 19: Invalid - impossible high score
     * Winner has 99 points (upper limit for data validation, but set should end at 25+)
     * This test ensures the function doesn't reject high but valid scores
     */
    it("should validate highest possible set score (99:97)", () => {
      const setScores: SetScores = {
        sets: [
          { home: 99, away: 97 }, // Valid: high score, 2+ point lead
          { home: 25, away: 23 },
          { home: 25, away: 22 },
        ],
      };

      expect(validateSetScores(setScores, 3, 0)).toBe(true);
    });

    /**
     * Test Case 20: All valid volleyball outcomes
     * Comprehensive test of all 6 possible valid match results
     */
    it("should correctly validate all 6 valid volleyball match outcomes", () => {
      const validOutcomes = [
        {
          sets: [
            { home: 25, away: 20 },
            { home: 25, away: 21 },
            { home: 25, away: 22 },
          ],
          homeScore: 3,
          awayScore: 0,
          description: "3:0 - home sweep",
        },
        {
          sets: [
            { home: 25, away: 23 },
            { home: 25, away: 22 },
            { home: 24, away: 26 },
            { home: 25, away: 20 },
          ],
          homeScore: 3,
          awayScore: 1,
          description: "3:1 - home dominant",
        },
        {
          sets: [
            { home: 25, away: 23 },
            { home: 22, away: 25 },
            { home: 25, away: 20 },
            { home: 18, away: 25 },
            { home: 25, away: 23 },
          ],
          homeScore: 3,
          awayScore: 2,
          description: "3:2 - home close win",
        },
        {
          sets: [
            { home: 25, away: 23 },
            { home: 22, away: 25 },
            { home: 25, away: 20 },
            { home: 18, away: 25 },
            { home: 25, away: 27 },
          ],
          homeScore: 2,
          awayScore: 3,
          description: "2:3 - away close win",
        },
        {
          sets: [
            { home: 20, away: 25 },
            { home: 25, away: 22 },
            { home: 21, away: 25 },
            { home: 19, away: 25 },
          ],
          homeScore: 1,
          awayScore: 3,
          description: "1:3 - away dominant",
        },
        {
          sets: [
            { home: 20, away: 25 },
            { home: 21, away: 25 },
            { home: 19, away: 25 },
          ],
          homeScore: 0,
          awayScore: 3,
          description: "0:3 - away sweep",
        },
      ];

      validOutcomes.forEach(({ sets, homeScore, awayScore, description }) => {
        const result = validateSetScores({ sets }, homeScore, awayScore);
        expect(result, description).toBe(true);
      });
    });
  });

  describe("updateMatchResult", () => {
    let mockSupabase: SupabaseClient;
    const testLeagueId = "550e8400-e29b-41d4-a716-446655440000";
    const testMatchId = "660e8400-e29b-41d4-a716-446655440001";
    const testUserId = "123e4567-e89b-12d3-a456-426614174000";

    beforeEach(() => {
      // Create a fresh mock Supabase client for each test
      mockSupabase = {
        from: vi.fn(),
      } as unknown as SupabaseClient;

      // Reset the mocked verifyLeagueOwnership for each test
      vi.mocked(verifyLeagueOwnership).mockResolvedValue(undefined);
    });

    /**
     * Test Case 1: Simple result without set_scores (backward compatible)
     * Verifies existing behavior still works
     */
    it("should update match result without set_scores (backward compatible)", async () => {
      const mockSelect = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          eq: vi.fn().mockReturnValue({
            single: vi.fn().mockResolvedValue({
              data: { id: testMatchId, league_id: testLeagueId, status: "SCHEDULED" },
              error: null,
            }),
          }),
        }),
      });

      const mockUpdate = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          select: vi.fn().mockReturnValue({
            single: vi.fn().mockResolvedValue({
              data: {
                id: testMatchId,
                status: "FINISHED",
                home_score: 3,
                away_score: 1,
              },
              error: null,
            }),
          }),
        }),
      });

      let callCount = 0;
      (mockSupabase.from as ReturnType<typeof vi.fn>).mockImplementation((table: string) => {
        if (table === "matches") {
          callCount++;
          if (callCount === 1) {
            // First call: verify match exists
            return { select: mockSelect };
          } else {
            // Second call: update match
            return { update: mockUpdate };
          }
        }
        return {};
      });

      const command: AddMatchResultCommand = {
        home_score: 3,
        away_score: 1,
      };

      const result = await updateMatchResult(testLeagueId, testMatchId, command, testUserId, mockSupabase);

      expect(result).toEqual({
        id: testMatchId,
        status: "FINISHED",
        home_score: 3,
        away_score: 1,
      });
    });

    /**
     * Test Case 2: Result with valid set_scores
     * Verifies set_scores are stored in the database
     */
    it("should update match result with valid set_scores", async () => {
      const mockSelect = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          eq: vi.fn().mockReturnValue({
            single: vi.fn().mockResolvedValue({
              data: { id: testMatchId, league_id: testLeagueId, status: "SCHEDULED" },
              error: null,
            }),
          }),
        }),
      });

      const mockUpdate = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          select: vi.fn().mockReturnValue({
            single: vi.fn().mockResolvedValue({
              data: {
                id: testMatchId,
                status: "FINISHED",
                home_score: 3,
                away_score: 1,
              },
              error: null,
            }),
          }),
        }),
      });

      let callCount = 0;
      (mockSupabase.from as ReturnType<typeof vi.fn>).mockImplementation((table: string) => {
        if (table === "matches") {
          callCount++;
          if (callCount === 1) {
            return { select: mockSelect };
          } else {
            return { update: mockUpdate };
          }
        }
        return {};
      });

      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 },
          { home: 25, away: 22 },
          { home: 24, away: 26 },
          { home: 25, away: 20 },
        ],
      };

      const command: AddMatchResultCommand = {
        home_score: 3,
        away_score: 1,
        set_scores: setScores,
      };

      const result = await updateMatchResult(testLeagueId, testMatchId, command, testUserId, mockSupabase);

      expect(result).toEqual({
        id: testMatchId,
        status: "FINISHED",
        home_score: 3,
        away_score: 1,
      });

      // Verify update was called with set_scores
      expect(mockUpdate).toHaveBeenCalledWith(
        expect.objectContaining({
          set_scores: setScores,
        })
      );
    });

    /**
     * Test Case 3: Result with invalid set_scores should throw error
     * Validates set_scores before database update
     */
    it("should reject result with invalid set_scores (mismatch with final score)", async () => {
      const mockSelect = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          eq: vi.fn().mockReturnValue({
            single: vi.fn().mockResolvedValue({
              data: { id: testMatchId, league_id: testLeagueId, status: "SCHEDULED" },
              error: null,
            }),
          }),
        }),
      });

      (mockSupabase.from as ReturnType<typeof vi.fn>).mockImplementation((table: string) => {
        if (table === "matches") {
          return { select: mockSelect };
        }
        return {};
      });

      // Invalid: set scores show 3:0 but final score is claimed as 2:3
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 },
          { home: 25, away: 22 },
          { home: 25, away: 20 },
        ],
      };

      const command: AddMatchResultCommand = {
        home_score: 2,
        away_score: 3,
        set_scores: setScores,
      };

      await expect(updateMatchResult(testLeagueId, testMatchId, command, testUserId, mockSupabase)).rejects.toThrow(
        "Invalid set scores"
      );
    });

    /**
     * Test Case 4: Should throw MatchNotFoundError when match doesn't exist
     */
    it("should throw MatchNotFoundError when match not found", async () => {
      const mockSelect = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          eq: vi.fn().mockReturnValue({
            single: vi.fn().mockResolvedValue({
              data: null,
              error: { message: "No rows found" },
            }),
          }),
        }),
      });

      (mockSupabase.from as ReturnType<typeof vi.fn>).mockImplementation((table: string) => {
        if (table === "matches") {
          return { select: mockSelect };
        }
        return {};
      });

      const command: AddMatchResultCommand = {
        home_score: 3,
        away_score: 1,
      };

      await expect(updateMatchResult(testLeagueId, testMatchId, command, testUserId, mockSupabase)).rejects.toThrow(
        MatchNotFoundError
      );
    });

    /**
     * Test Case 5: Should mark match as FINISHED
     */
    it("should mark match status as FINISHED", async () => {
      const mockSelect = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          eq: vi.fn().mockReturnValue({
            single: vi.fn().mockResolvedValue({
              data: { id: testMatchId, league_id: testLeagueId, status: "SCHEDULED" },
              error: null,
            }),
          }),
        }),
      });

      const mockUpdate = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          select: vi.fn().mockReturnValue({
            single: vi.fn().mockResolvedValue({
              data: {
                id: testMatchId,
                status: "FINISHED",
                home_score: 3,
                away_score: 0,
              },
              error: null,
            }),
          }),
        }),
      });

      let callCount = 0;
      (mockSupabase.from as ReturnType<typeof vi.fn>).mockImplementation((table: string) => {
        if (table === "matches") {
          callCount++;
          if (callCount === 1) {
            return { select: mockSelect };
          } else {
            return { update: mockUpdate };
          }
        }
        return {};
      });

      const command: AddMatchResultCommand = {
        home_score: 3,
        away_score: 0,
      };

      const result = await updateMatchResult(testLeagueId, testMatchId, command, testUserId, mockSupabase);

      expect(result.status).toBe("FINISHED");
      expect(mockUpdate).toHaveBeenCalledWith(
        expect.objectContaining({
          status: "FINISHED",
        })
      );
    });
  });

  describe("getMatchesByLeagueId", () => {
    let mockSupabase: SupabaseClient;
    const testLeagueId = "550e8400-e29b-41d4-a716-446655440000";
    const testUserId = "123e4567-e89b-12d3-a456-426614174000";

    beforeEach(() => {
      mockSupabase = {
        from: vi.fn(),
      } as unknown as SupabaseClient;

      // Reset the mocked verifyLeagueOwnership for each test
      vi.mocked(verifyLeagueOwnership).mockResolvedValue(undefined);
    });

    /**
     * Test Case 1: getMatchesByLeagueId should include set_scores when present
     */
    it("should return matches with set_scores when available", async () => {
      const setScores: SetScores = {
        sets: [
          { home: 25, away: 23 },
          { home: 25, away: 22 },
          { home: 24, away: 26 },
          { home: 25, away: 20 },
        ],
      };

      const mockSelect = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          order: vi.fn().mockResolvedValue({
            data: [
              {
                id: "match-uuid-1",
                scheduled_at: "2025-11-01T18:00:00Z",
                status: "FINISHED",
                home_score: 3,
                away_score: 1,
                set_scores: setScores,
                home_team: { id: "team-1", name: "Team A", logo_url: null },
                away_team: { id: "team-2", name: "Team B", logo_url: null },
              },
            ],
            error: null,
          }),
        }),
      });

      (mockSupabase.from as ReturnType<typeof vi.fn>).mockReturnValue({
        select: mockSelect,
      });

      const matches = await getMatchesByLeagueId(testLeagueId, testUserId, mockSupabase);

      expect(matches).toHaveLength(1);
      expect(matches[0].set_scores).toEqual(setScores);
      expect(matches[0].home_score).toBe(3);
      expect(matches[0].away_score).toBe(1);
    });

    /**
     * Test Case 2: getMatchesByLeagueId should handle null set_scores
     */
    it("should handle matches without set_scores (null)", async () => {
      const mockSelect = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          order: vi.fn().mockResolvedValue({
            data: [
              {
                id: "match-uuid-2",
                scheduled_at: "2025-11-08T18:00:00Z",
                status: "FINISHED",
                home_score: 3,
                away_score: 0,
                set_scores: null,
                home_team: { id: "team-1", name: "Team A", logo_url: null },
                away_team: { id: "team-3", name: "Team C", logo_url: null },
              },
            ],
            error: null,
          }),
        }),
      });

      (mockSupabase.from as ReturnType<typeof vi.fn>).mockReturnValue({
        select: mockSelect,
      });

      const matches = await getMatchesByLeagueId(testLeagueId, testUserId, mockSupabase);

      expect(matches).toHaveLength(1);
      expect(matches[0].set_scores).toBeNull();
      expect(matches[0].home_score).toBe(3);
      expect(matches[0].away_score).toBe(0);
    });

    /**
     * Test Case 3: getMatchesByLeagueId should return matches ordered by scheduled_at
     */
    it("should return matches ordered by scheduled_at ascending", async () => {
      const mockSelect = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          order: vi.fn().mockResolvedValue({
            data: [
              {
                id: "match-1",
                scheduled_at: "2025-11-01T18:00:00Z",
                status: "FINISHED",
                home_score: 3,
                away_score: 1,
                set_scores: null,
                home_team: { id: "team-1", name: "Team A", logo_url: null },
                away_team: { id: "team-2", name: "Team B", logo_url: null },
              },
              {
                id: "match-2",
                scheduled_at: "2025-11-08T18:00:00Z",
                status: "SCHEDULED",
                home_score: null,
                away_score: null,
                set_scores: null,
                home_team: { id: "team-2", name: "Team B", logo_url: null },
                away_team: { id: "team-3", name: "Team C", logo_url: null },
              },
            ],
            error: null,
          }),
        }),
      });

      (mockSupabase.from as ReturnType<typeof vi.fn>).mockReturnValue({
        select: mockSelect,
      });

      const matches = await getMatchesByLeagueId(testLeagueId, testUserId, mockSupabase);

      expect(matches).toHaveLength(2);
      expect(matches[0].scheduled_at).toBe("2025-11-01T18:00:00Z");
      expect(matches[1].scheduled_at).toBe("2025-11-08T18:00:00Z");

      // Verify order was called correctly
      expect(mockSelect).toHaveBeenCalledWith(expect.stringContaining("set_scores"));
    });

    /**
     * Test Case 4: getMatchesByLeagueId should support status filtering
     */
    it("should filter matches by status if provided", async () => {
      const mockSelect = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValueOnce({
          eq: vi.fn().mockReturnValue({
            order: vi.fn().mockResolvedValue({
              data: [
                {
                  id: "match-1",
                  scheduled_at: "2025-11-01T18:00:00Z",
                  status: "FINISHED",
                  home_score: 3,
                  away_score: 1,
                  set_scores: null,
                  home_team: { id: "team-1", name: "Team A", logo_url: null },
                  away_team: { id: "team-2", name: "Team B", logo_url: null },
                },
              ],
              error: null,
            }),
          }),
        }),
      });

      (mockSupabase.from as ReturnType<typeof vi.fn>).mockReturnValue({
        select: mockSelect,
      });

      const matches = await getMatchesByLeagueId(testLeagueId, testUserId, mockSupabase, MatchStatus.FINISHED);

      expect(matches).toHaveLength(1);
      expect(matches[0].status).toBe("FINISHED");
    });
  });

  describe("getMatchById", () => {
    let mockSupabase: SupabaseClient;
    const testMatchId = "770e8400-e29b-41d4-a716-446655440002";

    beforeEach(() => {
      mockSupabase = {
        from: vi.fn(),
      } as unknown as SupabaseClient;
    });

    /**
     * Test Case 1: Successfully retrieve a match by ID
     */
    it("should return full match details for a valid match ID", async () => {
      const mockMatchData = {
        id: testMatchId,
        scheduled_at: "2025-12-01T18:00:00Z",
        status: MatchStatus.FINISHED,
        home_score: 3,
        away_score: 2,
        set_scores: { sets: [] },
        home_team: { id: "team-a-uuid", name: "Team Alpha", logo_url: "logo_a.png" },
        away_team: { id: "team-b-uuid", name: "Team Beta", logo_url: "logo_b.png" },
        league: {
          id: "league-uuid-123",
          name: "Super League",
          season_name: "2025",
          user_id: "user-uuid-456",
        },
      };

      const mockSelect = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          single: vi.fn().mockResolvedValue({ data: mockMatchData, error: null }),
        }),
      });

      (mockSupabase.from as ReturnType<typeof vi.fn>).mockReturnValue({
        select: mockSelect,
      });

      const result = await getMatchById(testMatchId, mockSupabase);

      // Verify the main properties
      expect(result.id).toBe(testMatchId);
      expect(result.home_team.name).toBe("Team Alpha");
      expect(result.league.name).toBe("Super League");

      // Verify the structure of qr_code_data
      expect(result.qr_code_data).toEqual({
        league_uuid: mockMatchData.league.id,
        match_uuid: testMatchId,
        teams: {
          home_team_id: mockMatchData.home_team.id,
          away_team_id: mockMatchData.away_team.id,
        },
      });
    });

    /**
     * Test Case 2: Throw MatchNotFoundError for non-existent match ID
     */
    it("should throw MatchNotFoundError if match is not found", async () => {
      const mockSelect = vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          single: vi.fn().mockResolvedValue({ data: null, error: { message: "Not found" } }),
        }),
      });

      (mockSupabase.from as ReturnType<typeof vi.fn>).mockReturnValue({
        select: mockSelect,
      });

      await expect(getMatchById("non-existent-uuid", mockSupabase)).rejects.toThrow(MatchNotFoundError);
    });
  });
});
