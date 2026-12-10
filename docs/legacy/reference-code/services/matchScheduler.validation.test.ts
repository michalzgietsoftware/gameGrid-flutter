import { describe, it, expect } from "vitest";
import { generateDoubleRoundRobin } from "./matchScheduler.service";

/**
 * Input Validation Tests for generateDoubleRoundRobin
 *
 * These tests ensure that the function properly validates its inputs
 * and provides clear error messages for invalid configurations.
 */
describe("matchScheduler.service - Input Validation", () => {
  describe("generateDoubleRoundRobin - validation", () => {
    /**
     * Validation: Ensure teamIds is actually an array
     */
    it("should throw error if teamIds is not an array", () => {
      // @ts-expect-error - Testing invalid input
      expect(() => generateDoubleRoundRobin(null)).toThrow("teamIds must be an array");

      // @ts-expect-error - Testing invalid input
      expect(() => generateDoubleRoundRobin("not-an-array")).toThrow("teamIds must be an array");

      // @ts-expect-error - Testing invalid input
      expect(() => generateDoubleRoundRobin(123)).toThrow("teamIds must be an array");

      // @ts-expect-error - Testing invalid input
      expect(() => generateDoubleRoundRobin({ teams: [] })).toThrow("teamIds must be an array");
    });

    /**
     * Validation: Ensure minimum team count requirement
     * Double round-robin requires at least 2 teams to create a valid match
     */
    it("should throw error for insufficient teams (less than 2)", () => {
      expect(() => generateDoubleRoundRobin([])).toThrow(
        "This scheduling algorithm requires at least 2 teams, but got 0"
      );

      expect(() => generateDoubleRoundRobin(["team-1"])).toThrow(
        "This scheduling algorithm requires at least 2 teams, but got 1"
      );
    });

    /**
     * Validation: Ensure all team IDs are non-empty strings
     */
    it("should throw error if any team ID is invalid", () => {
      // Empty string
      expect(() => generateDoubleRoundRobin(["team-1", ""])).toThrow("All team IDs must be non-empty strings");

      // Null
      // @ts-expect-error - Testing invalid input
      expect(() => generateDoubleRoundRobin(["team-1", null])).toThrow("All team IDs must be non-empty strings");

      // Number instead of string
      // @ts-expect-error - Testing invalid input
      expect(() => generateDoubleRoundRobin(["team-1", 123])).toThrow("All team IDs must be non-empty strings");

      // Undefined
      // @ts-expect-error - Testing invalid input
      expect(() => generateDoubleRoundRobin(["team-1", undefined])).toThrow("All team IDs must be non-empty strings");

      // Boolean
      // @ts-expect-error - Testing invalid input
      expect(() => generateDoubleRoundRobin(["team-1", true])).toThrow("All team IDs must be non-empty strings");
    });

    /**
     * Valid: Minimum acceptable team count (2 teams)
     */
    it("should accept valid input with 2 teams (minimum)", () => {
      const matches = generateDoubleRoundRobin(["team-1", "team-2"]);
      expect(matches).toHaveLength(2); // 2 teams * (2 - 1) = 2 matches
    });

    /**
     * Valid: Standard team counts
     */
    it("should accept valid input with standard team counts", () => {
      // 3 teams
      expect(generateDoubleRoundRobin(["A", "B", "C"])).toHaveLength(6); // 3 * 2

      // 4 teams
      expect(generateDoubleRoundRobin(["A", "B", "C", "D"])).toHaveLength(12); // 4 * 3

      // 5 teams
      expect(generateDoubleRoundRobin(["A", "B", "C", "D", "E"])).toHaveLength(20); // 5 * 4
    });

    /**
     * Valid: Team IDs with various formats
     */
    it("should accept various valid team ID formats", () => {
      // UUID format
      const uuids = ["550e8400-e29b-41d4-a716-446655440000", "6ba7b810-9dad-11d1-80b4-00c04fd430c8"];
      expect(generateDoubleRoundRobin(uuids)).toHaveLength(2);

      // Numeric strings
      const numbers = ["1", "2", "3"];
      expect(generateDoubleRoundRobin(numbers)).toHaveLength(6); // 3 * 2

      // Simple names
      const names = ["Team Alpha", "Team Beta", "Team Gamma"];
      expect(generateDoubleRoundRobin(names)).toHaveLength(6); // 3 * 2

      // Mixed formats
      const mixed = ["team-1", "Team 2", "3", "TEAM_FOUR"];
      expect(generateDoubleRoundRobin(mixed)).toHaveLength(12); // 4 * 3
    });
  });
});
