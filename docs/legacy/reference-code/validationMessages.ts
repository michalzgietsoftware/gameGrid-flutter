/**
 * Centralized validation error messages.
 * Extracted to constants for maintainability and future i18n support.
 */
export const VALIDATION_MESSAGES = {
  // League validation messages
  LEAGUE_NAME_REQUIRED: "League name is required",
  LEAGUE_NAME_MAX_LENGTH: "League name cannot exceed 100 characters",
  SEASON_NAME_REQUIRED: "Season name is required",
  SEASON_NAME_MAX_LENGTH: "Season name cannot exceed 100 characters",
  START_DATE_INVALID_FORMAT: "Invalid date format. Use ISO 8601 format",
  START_DATE_IN_PAST: "Start date cannot be in the past",

  // Team validation messages
  TEAM_NAME_REQUIRED: "Team name is required",
  TEAM_NAME_MAX_LENGTH: "Team name cannot exceed 100 characters",
  LOGO_INVALID_URL: "Logo must be a valid URL",

  // Match result validation messages
  MATCH_HOME_SCORE_REQUIRED: "Home team score is required",
  MATCH_AWAY_SCORE_REQUIRED: "Away team score is required",
  MATCH_INVALID_SCORE: "Invalid match score. Must be a valid volleyball score (3:0, 3:1, 3:2, 2:3, 1:3, 0:3)",

  // Set scores validation messages
  SET_SCORES_INVALID_FORMAT: "Invalid set scores format. Must be an object with 'sets' array",
  SET_SCORES_TOO_FEW: "Minimum 3 sets required",
  SET_SCORES_TOO_MANY: "Maximum 5 sets allowed",
  SET_SCORES_MISMATCH: "Set scores do not match final result. Total sets won must equal final score",
  SET_SCORE_HOME_REQUIRED: "Home team score is required for each set",
  SET_SCORE_AWAY_REQUIRED: "Away team score is required for each set",
  SET_SCORE_INVALID_RANGE: "Set score must be between 0 and 99 points",
  SET_SCORE_INVALID_WINNER: "Set winner must reach 25+ points with a 2+ point lead",

  // Password validation messages
  PASSWORD_REQUIRED: "Password is required",
  PASSWORD_MIN_LENGTH: "Password must be at least 8 characters",
  OLD_PASSWORD_REQUIRED: "Current password is required",
  NEW_PASSWORD_REQUIRED: "New password is required",
  CONFIRM_PASSWORD_REQUIRED: "Please confirm your new password",
  PASSWORDS_DO_NOT_MATCH: "Passwords do not match",
} as const;
