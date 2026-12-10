import { describe, it, expect, vi, beforeEach } from "vitest";
import { generateLeagueSchedule } from "./schedule.service";
import { supabaseClient } from "../../db/supabase.client";
import {
  InvalidParameterError,
  LeagueNotFoundError,
  NotEnoughTeamsError,
  TooManyTeamsError,
  ScheduleAlreadyStartedError,
} from "./errors";

// Helper type for mocking Supabase RPC responses
interface SupabaseRpcResponse<T> {
  data: T | null;
  error: { message: string; details?: string; hint?: string; code?: string; name?: string } | null;
  count: null;
  status: number;
  statusText: string;
}

// Mock Supabase client
vi.mock("../../db/supabase.client", () => ({
  supabaseClient: {
    from: vi.fn(),
    rpc: vi.fn(),
  },
}));

describe("schedule.service", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  describe("generateLeagueSchedule", () => {
    describe("Parameter validation", () => {
      it("should throw InvalidParameterError when leagueId is missing", async () => {
        await expect(generateLeagueSchedule("", "user-123", supabaseClient)).rejects.toThrow(InvalidParameterError);
      });

      it("should throw InvalidParameterError when userId is missing", async () => {
        await expect(generateLeagueSchedule("league-123", "", supabaseClient)).rejects.toThrow(InvalidParameterError);
      });

      it("should throw InvalidParameterError when leagueId is not a string", async () => {
        // @ts-expect-error - Testing invalid input
        await expect(generateLeagueSchedule(null, "user-123", supabaseClient)).rejects.toThrow(InvalidParameterError);
      });
    });

    describe("League validation", () => {
      it("should throw LeagueNotFoundError when league does not exist", async () => {
        const mockFrom = vi.fn().mockReturnValue({
          select: vi.fn().mockReturnValue({
            eq: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                single: vi.fn().mockResolvedValue({
                  data: null,
                  error: { message: "Not found" },
                }),
              }),
            }),
          }),
        });

        vi.mocked(supabaseClient.from).mockImplementation(mockFrom);

        await expect(generateLeagueSchedule("league-123", "user-123", supabaseClient)).rejects.toThrow(
          LeagueNotFoundError
        );
      });

      it("should throw LeagueNotFoundError when user is not the owner", async () => {
        const mockFrom = vi.fn().mockReturnValue({
          select: vi.fn().mockReturnValue({
            eq: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                single: vi.fn().mockResolvedValue({
                  data: null,
                  error: null,
                }),
              }),
            }),
          }),
        });

        vi.mocked(supabaseClient.from).mockImplementation(mockFrom);

        await expect(generateLeagueSchedule("league-123", "user-123", supabaseClient)).rejects.toThrow(
          LeagueNotFoundError
        );
      });
    });

    describe("Team count validation", () => {
      it("should throw NotEnoughTeamsError when league has less than 4 teams", async () => {
        const mockFrom = vi
          .fn()
          .mockReturnValueOnce({
            // First call: leagues
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  single: vi.fn().mockResolvedValue({
                    data: { id: "league-123" },
                    error: null,
                  }),
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            // Second call: teams
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                order: vi.fn().mockResolvedValue({
                  data: [{ id: "team-1" }, { id: "team-2" }, { id: "team-3" }],
                  error: null,
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            // Third call: finished matches check
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  limit: vi.fn().mockResolvedValue({
                    data: [], // No finished matches
                    error: null,
                  }),
                }),
              }),
            }),
          });

        vi.mocked(supabaseClient.from).mockImplementation(mockFrom);

        await expect(generateLeagueSchedule("league-123", "user-123", supabaseClient)).rejects.toThrow(
          NotEnoughTeamsError
        );
      });

      it("should throw TooManyTeamsError when league has more than 30 teams", async () => {
        const teams = Array.from({ length: 31 }, (_, i) => ({ id: `team-${i}` }));

        const mockFrom = vi
          .fn()
          .mockReturnValueOnce({
            // First call: leagues
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  single: vi.fn().mockResolvedValue({
                    data: { id: "league-123" },
                    error: null,
                  }),
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            // Second call: teams
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                order: vi.fn().mockResolvedValue({
                  data: teams,
                  error: null,
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            // Third call: finished matches check
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  limit: vi.fn().mockResolvedValue({
                    data: [], // No finished matches
                    error: null,
                  }),
                }),
              }),
            }),
          });

        vi.mocked(supabaseClient.from).mockImplementation(mockFrom);

        await expect(generateLeagueSchedule("league-123", "user-123", supabaseClient)).rejects.toThrow(
          TooManyTeamsError
        );
      });

      it("should throw ScheduleAlreadyStartedError when league has finished matches", async () => {
        const teams = Array.from({ length: 4 }, (_, i) => ({ id: `team-${i + 1}` }));

        const mockFrom = vi
          .fn()
          .mockReturnValueOnce({
            // First call: leagues
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  single: vi.fn().mockResolvedValue({
                    data: { id: "league-123" },
                    error: null,
                  }),
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            // Second call: teams
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                order: vi.fn().mockResolvedValue({
                  data: teams,
                  error: null,
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            // Third call: finished matches check
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  limit: vi.fn().mockResolvedValue({
                    data: [{ id: "match-1" }],
                    error: null,
                  }),
                }),
              }),
            }),
          });

        vi.mocked(supabaseClient.from).mockImplementation(mockFrom);

        await expect(generateLeagueSchedule("league-123", "user-123", supabaseClient)).rejects.toThrow(
          ScheduleAlreadyStartedError
        );
      });
    });

    describe("Schedule generation with valid data", () => {
      it("should generate correct number of matches for 4 teams (double round-robin)", async () => {
        const teams = [{ id: "team-1" }, { id: "team-2" }, { id: "team-3" }, { id: "team-4" }];

        const mockFrom = vi
          .fn()
          .mockReturnValueOnce({
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  single: vi.fn().mockResolvedValue({
                    data: { id: "league-123" },
                    error: null,
                  }),
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                order: vi.fn().mockResolvedValue({
                  data: teams,
                  error: null,
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            // Third call: finished matches check
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  limit: vi.fn().mockResolvedValue({
                    data: [], // No finished matches
                    error: null,
                  }),
                }),
              }),
            }),
          });

        vi.mocked(supabaseClient.from).mockImplementation(mockFrom);
        vi.mocked(supabaseClient.rpc).mockResolvedValue({
          data: [{ success: true, matches_created: 12, error_message: null }],
          error: null,
          count: null,
          status: 200,
          statusText: "OK",
        } satisfies SupabaseRpcResponse<{ success: boolean; matches_created: number; error_message: string | null }[]>);

        const result = await generateLeagueSchedule("league-123", "user-123", supabaseClient);

        // 4 teams: each team plays every other team twice (home + away)
        // Formula: n * (n - 1) = 4 * 3 = 12 matches
        expect(result).toBe(12);
      });

      it("should generate correct number of matches for 6 teams", async () => {
        const teams = Array.from({ length: 6 }, (_, i) => ({ id: `team-${i + 1}` }));

        const mockFrom = vi
          .fn()
          .mockReturnValueOnce({
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  single: vi.fn().mockResolvedValue({
                    data: { id: "league-123" },
                    error: null,
                  }),
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                order: vi.fn().mockResolvedValue({
                  data: teams,
                  error: null,
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            // Third call: finished matches check
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  limit: vi.fn().mockResolvedValue({
                    data: [], // No finished matches
                    error: null,
                  }),
                }),
              }),
            }),
          });

        vi.mocked(supabaseClient.from).mockImplementation(mockFrom);
        vi.mocked(supabaseClient.rpc).mockResolvedValue({
          data: [{ success: true, matches_created: 30, error_message: null }],
          error: null,
          count: null,
          status: 200,
          statusText: "OK",
        } satisfies SupabaseRpcResponse<{ success: boolean; matches_created: number; error_message: string | null }[]>);

        const result = await generateLeagueSchedule("league-123", "user-123", supabaseClient);

        // 6 teams: 6 * 5 = 30 matches
        expect(result).toBe(30);
      });

      it("should generate correct number of matches for 8 teams", async () => {
        const teams = Array.from({ length: 8 }, (_, i) => ({ id: `team-${i + 1}` }));

        const mockFrom = vi
          .fn()
          .mockReturnValueOnce({
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  single: vi.fn().mockResolvedValue({
                    data: { id: "league-123" },
                    error: null,
                  }),
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                order: vi.fn().mockResolvedValue({
                  data: teams,
                  error: null,
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            // Third call: finished matches check
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  limit: vi.fn().mockResolvedValue({
                    data: [], // No finished matches
                    error: null,
                  }),
                }),
              }),
            }),
          });

        vi.mocked(supabaseClient.from).mockImplementation(mockFrom);
        vi.mocked(supabaseClient.rpc).mockResolvedValue({
          data: [{ success: true, matches_created: 56, error_message: null }],
          error: null,
          count: null,
          status: 200,
          statusText: "OK",
        } satisfies SupabaseRpcResponse<{ success: boolean; matches_created: number; error_message: string | null }[]>);

        const result = await generateLeagueSchedule("league-123", "user-123", supabaseClient);

        // 8 teams: 8 * 7 = 56 matches
        expect(result).toBe(56);
      });
    });

    describe("Error handling", () => {
      it("should throw error when RPC call fails", async () => {
        const teams = Array.from({ length: 4 }, (_, i) => ({ id: `team-${i + 1}` }));

        const mockFrom = vi
          .fn()
          .mockReturnValueOnce({
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  single: vi.fn().mockResolvedValue({
                    data: { id: "league-123" },
                    error: null,
                  }),
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                order: vi.fn().mockResolvedValue({
                  data: teams,
                  error: null,
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            // Third call: finished matches check
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  limit: vi.fn().mockResolvedValue({
                    data: [], // No finished matches
                    error: null,
                  }),
                }),
              }),
            }),
          });

        vi.mocked(supabaseClient.from).mockImplementation(mockFrom);
        vi.mocked(supabaseClient.rpc).mockResolvedValue({
          data: null,
          error: { message: "RPC error", details: "", hint: "", code: "", name: "PostgrestError" },
          count: null,
          status: 500,
          statusText: "Internal Server Error",
        } satisfies SupabaseRpcResponse<{ success: boolean; matches_created: number; error_message: string | null }[]>);

        await expect(generateLeagueSchedule("league-123", "user-123", supabaseClient)).rejects.toThrow(
          "Failed to execute atomic schedule generation"
        );
      });

      it("should throw error when stored procedure returns failure", async () => {
        const teams = Array.from({ length: 4 }, (_, i) => ({ id: `team-${i + 1}` }));

        const mockFrom = vi
          .fn()
          .mockReturnValueOnce({
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  single: vi.fn().mockResolvedValue({
                    data: { id: "league-123" },
                    error: null,
                  }),
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                order: vi.fn().mockResolvedValue({
                  data: teams,
                  error: null,
                }),
              }),
            }),
          })
          .mockReturnValueOnce({
            // Third call: finished matches check
            select: vi.fn().mockReturnValue({
              eq: vi.fn().mockReturnValue({
                eq: vi.fn().mockReturnValue({
                  limit: vi.fn().mockResolvedValue({
                    data: [], // No finished matches
                    error: null,
                  }),
                }),
              }),
            }),
          });

        vi.mocked(supabaseClient.from).mockImplementation(mockFrom);
        vi.mocked(supabaseClient.rpc).mockResolvedValue({
          data: [{ success: false, matches_created: 0, error_message: "Database constraint violation" }],
          error: null,
          count: null,
          status: 200,
          statusText: "OK",
        } satisfies SupabaseRpcResponse<{ success: boolean; matches_created: number; error_message: string | null }[]>);

        await expect(generateLeagueSchedule("league-123", "user-123", supabaseClient)).rejects.toThrow(
          "Schedule generation failed: Database constraint violation"
        );
      });
    });
  });
});
