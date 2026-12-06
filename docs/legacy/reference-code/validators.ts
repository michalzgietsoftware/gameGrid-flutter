import { z } from "zod";
import { VALIDATION_MESSAGES } from "./validationMessages";

// #region League Validation

/**
 * Schema for creating a new league.
 * Validates league name, season name, start date, and optional public flag.
 * Used in CreateLeagueDialog and API POST /leagues
 */
export const CreateLeagueSchema = z
  .object({
    name: z
      .string()
      .min(1, VALIDATION_MESSAGES.LEAGUE_NAME_REQUIRED)
      .max(100, VALIDATION_MESSAGES.LEAGUE_NAME_MAX_LENGTH),
    season_name: z
      .string()
      .min(1, VALIDATION_MESSAGES.SEASON_NAME_REQUIRED)
      .max(100, VALIDATION_MESSAGES.SEASON_NAME_MAX_LENGTH),
    start_date: z.string().datetime(VALIDATION_MESSAGES.START_DATE_INVALID_FORMAT),
    is_public: z.boolean().optional().default(false),
  })
  .refine(
    (data) => {
      // Validate that start_date is not in the past
      const startDate = new Date(data.start_date);
      const today = new Date();
      today.setHours(0, 0, 0, 0); // Reset to start of day
      return startDate >= today;
    },
    {
      message: VALIDATION_MESSAGES.START_DATE_IN_PAST,
      path: ["start_date"],
    }
  );

/**
 * Type inferred from CreateLeagueSchema for TypeScript type safety.
 */
export type CreateLeagueFormData = z.infer<typeof CreateLeagueSchema>;

/**
 * Validates create league form data and returns either validated data or errors.
 * Used by CreateLeagueDialog for client-side validation.
 *
 * @param data - Raw form data to validate
 * @returns Object with success flag and either validated data or error map
 * @throws Never - All errors returned in result object
 *
 * @example
 * ```typescript
 * const result = validateCreateLeague({
 *   name: "Summer League",
 *   season_name: "2025",
 *   start_date: "2025-06-01T18:00:00Z",
 *   is_public: false
 * });
 * if (result.success) {
 *   await createLeague(result.data);
 * } else {
 *   console.log(result.errors);
 * }
 * ```
 */
export function validateCreateLeague(data: unknown) {
  return parseZodResult(CreateLeagueSchema.safeParse(data));
}

// #endregion

// #region Team Validation

/**
 * Schema for adding a new team to a league.
 * Validates team name (required, max 100 chars) and optional logo URL.
 * Used in AddTeamDialog and API POST /leagues/{id}/teams
 */
export const AddTeamSchema = z.object({
  name: z.string().min(1, VALIDATION_MESSAGES.TEAM_NAME_REQUIRED).max(100, VALIDATION_MESSAGES.TEAM_NAME_MAX_LENGTH),
  logo_url: z.string().url(VALIDATION_MESSAGES.LOGO_INVALID_URL).nullable().optional(),
});

/**
 * Type inferred from AddTeamSchema for TypeScript type safety.
 */
export type AddTeamFormData = z.infer<typeof AddTeamSchema>;

/**
 * Schema for updating an existing team.
 * All fields are optional to allow partial updates.
 * Used in EditTeamDialog and API PATCH /leagues/{id}/teams/{teamId}
 */
export const UpdateTeamSchema = z.object({
  name: z
    .string()
    .min(1, VALIDATION_MESSAGES.TEAM_NAME_REQUIRED)
    .max(100, VALIDATION_MESSAGES.TEAM_NAME_MAX_LENGTH)
    .optional(),
  logo_url: z.string().url(VALIDATION_MESSAGES.LOGO_INVALID_URL).nullable().optional(),
});

/**
 * Type inferred from UpdateTeamSchema for TypeScript type safety.
 */
export type UpdateTeamFormData = z.infer<typeof UpdateTeamSchema>;

/**
 * Parses a Zod validation result into a standardized format.
 * Extracts error messages by field path.
 *
 * @param result - Zod safe parse result
 * @returns Object with success flag and either data or error map
 */
function parseZodResult<T>(
  result: z.SafeParseReturnType<unknown, T>
): { success: true; data: T } | { success: false; errors: Record<string, string[]> } {
  if (result.success) {
    return { success: true, data: result.data };
  }

  // Extract error messages by field
  const errorMap: Record<string, string[]> = {};
  result.error.errors.forEach((err) => {
    const path = err.path.join(".");
    if (!errorMap[path]) {
      errorMap[path] = [];
    }
    errorMap[path].push(err.message);
  });

  return { success: false, errors: errorMap };
}

/**
 * Validates add team form data and returns either validated data or errors.
 * Used by AddTeamDialog for client-side validation.
 *
 * @param data - Raw form data to validate
 * @returns Object with success flag and either validated data or error map
 * @throws Never - All errors returned in result object
 *
 * @example
 * ```typescript
 * const result = validateAddTeam({ name: "Team A", logo_url: null });
 * if (result.success) {
 *   await addTeam(result.data);
 * } else {
 *   console.log(result.errors); // { name: ["Team name is required"] }
 * }
 * ```
 */
export function validateAddTeam(data: unknown) {
  return parseZodResult(AddTeamSchema.safeParse(data));
}

/**
 * Validates update team form data and returns either validated data or errors.
 * Used by EditTeamDialog for client-side validation.
 *
 * @param data - Raw form data to validate
 * @returns Object with success flag and either validated data or error map
 * @throws Never - All errors returned in result object
 *
 * @example
 * ```typescript
 * const result = validateUpdateTeam({ name: "New Team Name" });
 * if (result.success) {
 *   await updateTeam(teamId, result.data);
 * } else {
 *   console.log(result.errors); // { name: ["Nazwa drużyny jest wymagana"] }
 * }
 * ```
 */
export function validateUpdateTeam(data: unknown) {
  return parseZodResult(UpdateTeamSchema.safeParse(data));
}

// #region Match Result & Set Scores Validation

/**
 * Schema for validating a single set's scores.
 * Both home and away scores must be integers between 0-99.
 */
export const SetScoreSchema = z.object({
  home: z
    .number()
    .int()
    .min(0, VALIDATION_MESSAGES.SET_SCORE_INVALID_RANGE)
    .max(99, VALIDATION_MESSAGES.SET_SCORE_INVALID_RANGE),
  away: z
    .number()
    .int()
    .min(0, VALIDATION_MESSAGES.SET_SCORE_INVALID_RANGE)
    .max(99, VALIDATION_MESSAGES.SET_SCORE_INVALID_RANGE),
});

/**
 * Type inferred from SetScoreSchema for TypeScript type safety.
 */
export type SetScoreFormData = z.infer<typeof SetScoreSchema>;

/**
 * Schema for validating set-by-set scoring container.
 * Must contain array of 3-5 sets.
 */
export const SetScoresSchema = z.object({
  sets: z
    .array(SetScoreSchema)
    .min(3, VALIDATION_MESSAGES.SET_SCORES_TOO_FEW)
    .max(5, VALIDATION_MESSAGES.SET_SCORES_TOO_MANY),
});

/**
 * Type inferred from SetScoresSchema for TypeScript type safety.
 */
export type SetScoresFormData = z.infer<typeof SetScoresSchema>;

/**
 * Schema for submitting a match result.
 * Supports both simple results (just scores) and detailed results (with set scores).
 * When set_scores is provided, must be consistent with final scores.
 */
export const MatchResultSchema = z
  .object({
    home_score: z
      .number()
      .int()
      .min(0, VALIDATION_MESSAGES.MATCH_INVALID_SCORE)
      .max(3, VALIDATION_MESSAGES.MATCH_INVALID_SCORE),
    away_score: z
      .number()
      .int()
      .min(0, VALIDATION_MESSAGES.MATCH_INVALID_SCORE)
      .max(3, VALIDATION_MESSAGES.MATCH_INVALID_SCORE),
    set_scores: SetScoresSchema.optional(),
  })
  .refine(
    (data) => {
      // Valid volleyball scores: 3:0, 3:1, 3:2, 2:3, 1:3, 0:3
      const validScores = [
        [3, 0],
        [3, 1],
        [3, 2],
        [2, 3],
        [1, 3],
        [0, 3],
      ];
      return validScores.some(([home, away]) => data.home_score === home && data.away_score === away);
    },
    {
      message: VALIDATION_MESSAGES.MATCH_INVALID_SCORE,
      path: ["home_score", "away_score"],
    }
  )
  .refine(
    (data) => {
      // If set_scores is provided, validate consistency and volleyball rules
      if (!data.set_scores) {
        return true;
      }

      const sets = data.set_scores.sets;

      // Count sets won by each team
      let homeWins = 0;
      let awayWins = 0;

      for (const [i, set] of sets.entries()) {
        // Validate set winning rules: winner must reach 25+ (15+ in 5th set) and have 2+ point lead
        const homeScore = set.home;
        const awayScore = set.away;
        const isFifthSet = i === 4;
        const winThreshold = isFifthSet ? 15 : 25;

        if (homeScore > awayScore) {
          if (homeScore < winThreshold || homeScore - awayScore < 2) {
            return false;
          }
          homeWins++;
        } else if (awayScore > homeScore) {
          if (awayScore < winThreshold || awayScore - homeScore < 2) {
            return false;
          }
          awayWins++;
        } else {
          // Scores cannot be equal in volleyball
          return false;
        }
      }

      // Validate consistency: set wins must match final scores
      return homeWins === data.home_score && awayWins === data.away_score;
    },
    {
      message: VALIDATION_MESSAGES.SET_SCORES_MISMATCH,
      path: ["set_scores"],
    }
  );

/**
 * Type inferred from MatchResultSchema for TypeScript type safety.
 */
export type MatchResultFormData = z.infer<typeof MatchResultSchema>;

/**
 * Validates match result form data and returns either validated data or errors.
 * Supports both simple results (just scores) and detailed results (with set scores).
 *
 * @param data - Raw form data to validate
 * @returns Object with success flag and either validated data or error map
 * @throws Never - All errors returned in result object
 *
 * @example
 * ```typescript
 * // Simple result
 * const result = validateMatchResult({ home_score: 3, away_score: 1 });
 *
 * // Detailed result with set scores
 * const detailed = validateMatchResult({
 *   home_score: 3,
 *   away_score: 1,
 *   set_scores: {
 *     sets: [
 *       { home: 25, away: 23 },
 *       { home: 25, away: 22 },
 *       { home: 24, away: 26 },
 *       { home: 25, away: 20 }
 *     ]
 *   }
 * });
 * ```
 */
export function validateMatchResult(data: unknown) {
  return parseZodResult(MatchResultSchema.safeParse(data));
}

/**
 * Validates set scores only and returns either validated data or errors.
 * Useful for validating set scores independently.
 *
 * @param data - Raw set scores data to validate
 * @returns Object with success flag and either validated data or error map
 * @throws Never - All errors returned in result object
 */
export function validateSetScores(data: unknown) {
  return parseZodResult(SetScoresSchema.safeParse(data));
}

// #endregion

// #region Password Change Validation

/**
 * Schema for changing password for logged-in users.
 * Requires old password verification, new password, and confirmation.
 * Used in ChangePasswordForm and API POST /auth/update-password (authenticated context)
 */
export const ChangePasswordSchema = z
  .object({
    old_password: z.string().min(1, VALIDATION_MESSAGES.OLD_PASSWORD_REQUIRED),
    password: z.string().min(8, VALIDATION_MESSAGES.PASSWORD_MIN_LENGTH),
    confirm_password: z.string().min(1, VALIDATION_MESSAGES.CONFIRM_PASSWORD_REQUIRED),
  })
  .refine((data) => data.password === data.confirm_password, {
    message: VALIDATION_MESSAGES.PASSWORDS_DO_NOT_MATCH,
    path: ["confirm_password"],
  });

/**
 * Type inferred from ChangePasswordSchema for TypeScript type safety.
 */
export type ChangePasswordFormData = z.infer<typeof ChangePasswordSchema>;

/**
 * Validates change password form data and returns either validated data or errors.
 * Used by ChangePasswordForm for client-side validation.
 *
 * @param data - Raw form data to validate
 * @returns Object with success flag and either validated data or error map
 * @throws Never - All errors returned in result object
 *
 * @example
 * ```typescript
 * const result = validateChangePassword({
 *   old_password: "oldpass123",
 *   password: "newpass123",
 *   confirm_password: "newpass123"
 * });
 * if (result.success) {
 *   await changePassword(result.data);
 * } else {
 *   console.log(result.errors);
 * }
 * ```
 */
export function validateChangePassword(data: unknown) {
  return parseZodResult(ChangePasswordSchema.safeParse(data));
}

// #endregion
