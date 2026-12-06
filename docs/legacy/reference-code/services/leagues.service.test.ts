import { describe, it, expect, vi, beforeEach } from "vitest";
import { deleteLeague, verifyLeagueOwnership } from "./leagues.service";
import { LeagueNotFoundError } from "./errors";
import type { SupabaseClient } from "../../db/supabase.client";

/**
 * Unit tests for deleteLeague service function
 *
 * Tests cover:
 * 1. Successful deletion of a league owned by the user
 * 2. Attempting to delete a non-existent league (404)
 * 3. Attempting to delete a league owned by another user (404)
 * 4. Database error during deletion
 * 5. Verification that CASCADE deletes related data
 */
describe("deleteLeague", () => {
  let mockSupabase: SupabaseClient;
  const testLeagueId = "550e8400-e29b-41d4-a716-446655440000";
  const testUserId = "123e4567-e89b-12d3-a456-426614174000";
  const otherUserId = "987e6543-e21b-12d3-a456-426614174999";

  beforeEach(() => {
    // Create a fresh mock Supabase client for each test
    mockSupabase = {
      from: vi.fn(),
    } as unknown as SupabaseClient;
  });

  it("should successfully delete a league owned by the user", async () => {
    // Mock the verification query (league exists, belongs to user, and is PLANNED)
    const mockSelect = vi.fn().mockReturnValue({
      eq: vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          single: vi.fn().mockResolvedValue({
            data: { id: testLeagueId, status: "PLANNED", user_id: testUserId },
            error: null,
          }),
        }),
      }),
    });

    // Mock the delete query
    const mockDelete = vi.fn().mockReturnValue({
      eq: vi.fn().mockReturnValue({
        eq: vi.fn().mockResolvedValue({
          error: null,
        }),
      }),
    });

    // Setup the mock to return different chains for select vs delete
    (mockSupabase.from as ReturnType<typeof vi.fn>).mockImplementation((table: string) => {
      if (table === "leagues") {
        // First call is for verification (select), second is for deletion
        const callCount = (mockSupabase.from as ReturnType<typeof vi.fn>).mock.calls.length;
        if (callCount === 1) {
          return { select: mockSelect };
        } else {
          return { delete: mockDelete };
        }
      }
      return {};
    });

    // Execute the deletion
    await expect(deleteLeague(testLeagueId, testUserId, mockSupabase)).resolves.toBeUndefined();

    // Verify that the verification query was called with "*" (getLeagueById uses select("*"))
    expect(mockSupabase.from).toHaveBeenCalledWith("leagues");
    expect(mockSelect).toHaveBeenCalledWith("*");

    // Verify that the delete query was called
    expect(mockDelete).toHaveBeenCalled();
  });

  it("should throw LeagueNotFoundError when league does not exist", async () => {
    // Mock the verification query to return no data (league not found)
    const mockSelect = vi.fn().mockReturnValue({
      eq: vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          single: vi.fn().mockResolvedValue({
            data: null,
            error: { code: "PGRST116", message: "No rows found" },
          }),
        }),
      }),
    });

    (mockSupabase.from as ReturnType<typeof vi.fn>).mockReturnValue({
      select: mockSelect,
    });

    // Execute and expect error
    await expect(deleteLeague(testLeagueId, testUserId, mockSupabase)).rejects.toThrow(LeagueNotFoundError);

    // Verify that delete was NOT called (since verification failed)
    expect(mockSupabase.from).toHaveBeenCalledTimes(1);
  });

  it("should throw LeagueNotFoundError when user does not own the league", async () => {
    // Mock the verification query to return no data (user doesn't own league)
    const mockSelect = vi.fn().mockReturnValue({
      eq: vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          single: vi.fn().mockResolvedValue({
            data: null,
            error: { code: "PGRST116", message: "No rows found" },
          }),
        }),
      }),
    });

    (mockSupabase.from as ReturnType<typeof vi.fn>).mockReturnValue({
      select: mockSelect,
    });

    // Execute with a different user ID
    await expect(deleteLeague(testLeagueId, otherUserId, mockSupabase)).rejects.toThrow(LeagueNotFoundError);

    // Verify that delete was NOT called
    expect(mockSupabase.from).toHaveBeenCalledTimes(1);
  });

  it("should throw Error when database deletion fails", async () => {
    // Mock successful verification with PLANNED status
    const mockSelect = vi.fn().mockReturnValue({
      eq: vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          single: vi.fn().mockResolvedValue({
            data: { id: testLeagueId, status: "PLANNED", user_id: testUserId },
            error: null,
          }),
        }),
      }),
    });

    // Mock failed delete operation
    const mockDelete = vi.fn().mockReturnValue({
      eq: vi.fn().mockReturnValue({
        eq: vi.fn().mockResolvedValue({
          error: {
            code: "23503",
            message: "Foreign key constraint violation",
          },
        }),
      }),
    });

    (mockSupabase.from as ReturnType<typeof vi.fn>).mockImplementation((table: string) => {
      if (table === "leagues") {
        const callCount = (mockSupabase.from as ReturnType<typeof vi.fn>).mock.calls.length;
        if (callCount === 1) {
          return { select: mockSelect };
        } else {
          return { delete: mockDelete };
        }
      }
      return {};
    });

    // Execute and expect generic error
    await expect(deleteLeague(testLeagueId, testUserId, mockSupabase)).rejects.toThrow(/Failed to delete league/);
  });

  it("should verify CASCADE behavior through database constraints", async () => {
    /**
     * Note: This test verifies that the service function calls the delete operation
     * with the correct parameters. The actual CASCADE behavior is tested at the
     * database level through migrations and is verified in E2E tests.
     *
     * The CASCADE constraints are defined in migration 20251010184255_initial_schema.sql:
     * - teams.league_id references leagues(id) ON DELETE CASCADE
     * - matches.league_id references leagues(id) ON DELETE CASCADE
     */

    // Mock successful verification and deletion with PLANNED status
    const mockSelect = vi.fn().mockReturnValue({
      eq: vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          single: vi.fn().mockResolvedValue({
            data: { id: testLeagueId, status: "PLANNED", user_id: testUserId },
            error: null,
          }),
        }),
      }),
    });

    const mockEqChain = vi.fn().mockResolvedValue({ error: null });
    const mockEqFirst = vi.fn().mockReturnValue({ eq: mockEqChain });
    const mockDelete = vi.fn().mockReturnValue({ eq: mockEqFirst });

    (mockSupabase.from as ReturnType<typeof vi.fn>).mockImplementation((table: string) => {
      if (table === "leagues") {
        const callCount = (mockSupabase.from as ReturnType<typeof vi.fn>).mock.calls.length;
        if (callCount === 1) {
          return { select: mockSelect };
        } else {
          return { delete: mockDelete };
        }
      }
      return {};
    });

    // Execute deletion
    await deleteLeague(testLeagueId, testUserId, mockSupabase);

    // Verify that delete was called with both league_id AND user_id
    // This ensures row-level authorization
    expect(mockEqFirst).toHaveBeenCalledWith("id", testLeagueId);
    expect(mockEqChain).toHaveBeenCalledWith("user_id", testUserId);
  });
});

/**
 * Unit tests for verifyLeagueOwnership helper function
 */
describe("verifyLeagueOwnership", () => {
  let mockSupabase: SupabaseClient;
  const testLeagueId = "550e8400-e29b-41d4-a716-446655440000";
  const testUserId = "123e4567-e89b-12d3-a456-426614174000";

  beforeEach(() => {
    mockSupabase = {
      from: vi.fn(),
    } as unknown as SupabaseClient;
  });

  it("should resolve successfully when user owns the league", async () => {
    const mockSelect = vi.fn().mockReturnValue({
      eq: vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          single: vi.fn().mockResolvedValue({
            data: { id: testLeagueId },
            error: null,
          }),
        }),
      }),
    });

    (mockSupabase.from as ReturnType<typeof vi.fn>).mockReturnValue({
      select: mockSelect,
    });

    await expect(verifyLeagueOwnership(testLeagueId, testUserId, mockSupabase)).resolves.toBeUndefined();
  });

  it("should throw LeagueNotFoundError when league does not exist", async () => {
    const mockSelect = vi.fn().mockReturnValue({
      eq: vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          single: vi.fn().mockResolvedValue({
            data: null,
            error: { code: "PGRST116", message: "No rows found" },
          }),
        }),
      }),
    });

    (mockSupabase.from as ReturnType<typeof vi.fn>).mockReturnValue({
      select: mockSelect,
    });

    await expect(verifyLeagueOwnership(testLeagueId, testUserId, mockSupabase)).rejects.toThrow(LeagueNotFoundError);
  });

  it("should throw LeagueNotFoundError when user does not own the league", async () => {
    const mockSelect = vi.fn().mockReturnValue({
      eq: vi.fn().mockReturnValue({
        eq: vi.fn().mockReturnValue({
          single: vi.fn().mockResolvedValue({
            data: null,
            error: null,
          }),
        }),
      }),
    });

    (mockSupabase.from as ReturnType<typeof vi.fn>).mockReturnValue({
      select: mockSelect,
    });

    await expect(verifyLeagueOwnership(testLeagueId, testUserId, mockSupabase)).rejects.toThrow(LeagueNotFoundError);
  });
});
