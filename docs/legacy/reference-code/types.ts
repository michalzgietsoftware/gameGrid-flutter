import type { Tables, Database } from "./db/database.types";

// #region Auth DTOs and Commands
/**
 * Command model for user registration.
 * As specified in `POST /api/auth/register`.
 */
export interface RegisterUserCommand {
  email: string;
  password: string;
}

/**
 * Command model for user login.
 * As specified in `POST /api/auth/login`.
 */
export interface LoginUserCommand {
  email: string;
  password: string;
}

/**
 * Command model for password reset request.
 * As specified in `POST /api/auth/reset-password`.
 */
export interface ResetPasswordCommand {
  email: string;
}

/**
 * Command model for updating password.
 * Supports two contexts:
 * 1. Reset flow (from email link): only `password` required
 * 2. Change password (logged-in user): `old_password` + `password` required
 * As specified in `POST /api/auth/update-password`.
 */
export interface UpdatePasswordCommand {
  password: string;
  old_password?: string; // Required when user is authenticated (context-dependent)
}

/**
 * DTO for authentication response containing user information.
 */
export interface AuthUserDto {
  id: string;
  email: string;
  email_confirmed_at?: string;
}

/**
 * DTO for successful authentication response.
 */
export interface AuthResponseDto {
  user: AuthUserDto;
  message?: string;
}

/**
 * Web session object for browser-based authentication.
 * Contains refresh_token for automatic session renewal.
 */
export interface WebSession {
  user: {
    id: string;
    email: string;
  };
  access_token: string;
  refresh_token: string;
  expires_at?: number;
}

/**
 * Mobile session object for mobile app authentication.
 * Does NOT contain refresh_token - mobile apps handle token refresh independently.
 */
export interface MobileSession {
  user: {
    id: string;
    email: string;
  };
  access_token: string;
}

/**
 * Union type for all session types.
 * Used throughout the application for session management.
 */
export type AppSession = WebSession | MobileSession;

/**
 * Type guard to check if a session is a web session.
 * @param session - Session to check
 * @returns true if session is WebSession, false if MobileSession
 */
export function isWebSession(session: AppSession): session is WebSession {
  return "refresh_token" in session;
}

/**
 * DTO for external login response (mobile apps).
 * Returns both tokens for mobile app to manage refresh independently.
 * Format matches mobile-auth.md specification.
 */
export interface ExternalLoginResponseDto {
  user: AuthUserDto;
  session: {
    access_token: string;
    refresh_token: string;
    expires_in: number; // Seconds until access_token expires (default: 3600 for Supabase)
  };
}

/**
 * Validation error for a single field
 */
export interface ValidationError {
  field: string;
  message: string;
}

/**
 * Standard error response from API endpoints
 */
export interface ErrorResponse {
  message: string;
  errors?: ValidationError[];
}
// #endregion

// #region Base Entities
export type League = Tables<"leagues">;
export type Team = Tables<"teams">;
export type Match = Tables<"matches">;
export type Standing = Tables<"league_standings">;

/**
 * League lifecycle status type
 * PLANNED: League is being set up, teams can be added/removed
 * STARTED: League is active, teams are frozen, matches are being played
 * FINISHED: All matches completed, league is in read-only state
 */
export type LeagueStatus = Database["public"]["Enums"]["league_status"];

/**
 * League status constants for runtime comparisons
 */
export const LeagueStatusValues = {
  PLANNED: "PLANNED" as LeagueStatus,
  STARTED: "STARTED" as LeagueStatus,
  FINISHED: "FINISHED" as LeagueStatus,
} as const;
// #endregion

// #region League DTOs and Commands
/**
 * DTO for a league item in a list.
 * Represents a subset of the League entity.
 * As specified in `GET /leagues`.
 */
export type LeagueDto = Pick<
  League,
  "id" | "name" | "season_name" | "created_at" | "status" | "start_date" | "is_public"
>;

/**
 * DTO for grouped leagues response (by status).
 * As specified in `GET /leagues`.
 */
export interface LeaguesGroupedResponseDto {
  planned: LeagueDto[];
  started: LeagueDto[];
  finished: LeagueDto[];
}

/**
 * DTO for the paginated response of leagues (legacy).
 * As specified in `GET /leagues`.
 * @deprecated Use LeaguesGroupedResponseDto instead
 */
export interface LeaguesResponseDto {
  data: LeagueDto[];
  pagination: {
    page: number;
    page_size: number;
    total: number;
  };
}

/**
 * Command model for creating a new league.
 * Contains only user-submittable fields.
 * As specified in `POST /leagues`.
 */
export interface CreateLeagueCommand {
  name: string;
  season_name: string;
  start_date: string; // ISO 8601 datetime string
  is_public?: boolean; // Default: false (private league)
}

/**
 * DTO for the detailed view of a newly created league.
 * As specified in `POST /leagues` response.
 */
export type LeagueDetailsDto = Pick<
  League,
  "id" | "name" | "season_name" | "user_id" | "created_at" | "status" | "start_date" | "finished_at" | "is_public"
>;

/**
 * Command model for archiving a league.
 * As specified in `POST /leagues/{league_id}/archive`.
 */
export interface ArchiveLeagueCommand {
  league_id: string;
}
// #endregion

// #region Team DTOs and Commands
/**
 * DTO for a team within a league.
 * As specified in `GET /leagues/{league_id}/teams`.
 */
export type TeamDto = Pick<Team, "id" | "name" | "logo_url">;

/**
 * DTO for an updated team. It has the same shape as `TeamDto`.
 * As specified in `PATCH /teams/{team_id}` response.
 */
export type UpdatedTeamDto = TeamDto;

/**
 * Command model for adding a new team to a league.
 * As specified in `POST /leagues/{league_id}/teams`.
 */
export type AddTeamCommand = Pick<Team, "name" | "logo_url">;

/**
 * DTO for the detailed view of a newly created team.
 * As specified in `POST /leagues/{league_id}/teams` response.
 */
export type TeamDetailsDto = Pick<Team, "id" | "league_id" | "name" | "logo_url">;

/**
 * Command model for updating a team's details.
 * All fields are optional.
 * As specified in `PATCH /teams/{team_id}`.
 */
export type UpdateTeamCommand = Partial<Pick<Team, "name" | "logo_url">>;
// #endregion

// #region Match & Schedule DTOs and Commands
/**
 * Enum for match status values.
 * Represents the current state of a match.
 */
export enum MatchStatus {
  SCHEDULED = "SCHEDULED",
  FINISHED = "FINISHED",
}

/**
 * DTO for the response after generating a league schedule.
 * As specified in `POST /leagues/{league_id}/schedule`.
 */
export interface ScheduleGenerationResponseDto {
  message: string;
  matches_created: number;
}

/**
 * Represents a single set's scores in a volleyball match.
 * @example { home: 25, away: 23 }
 */
export interface SetScore {
  home: number;
  away: number;
}

/**
 * Container for detailed set-by-set scoring.
 * Optional feature for detailed match results.
 * @example { "sets": [{"home": 25, "away": 23}, {"home": 25, "away": 22}, ...] }
 */
export interface SetScores {
  sets: SetScore[];
}

/**
 * Represents the nested team information within a MatchDto.
 */
type TeamInMatchDto = Pick<Team, "id" | "name" | "logo_url">;

/**
 * DTO for a league match, with expanded team information.
 * Omits foreign keys and replaces them with nested objects.
 * As specified in `GET /leagues/{league_id}/matches`.
 * Includes optional set_scores for detailed match results.
 */
export type MatchDto = Omit<Match, "home_team_id" | "away_team_id" | "league_id" | "set_scores"> & {
  home_team: TeamInMatchDto;
  away_team: TeamInMatchDto;
  set_scores?: SetScores | null;
};

/**
 * Command model for submitting a match result.
 * Supports optional detailed set-by-set scoring.
 * As specified in `PATCH /api/leagues/{league_id}/matches/{match_id}`.
 */
export type AddMatchResultCommand = Pick<Match, "home_score" | "away_score"> & {
  set_scores?: SetScores;
};

/**
 * DTO for a match after a result has been added.
 * Includes optional set-by-set scoring for detailed match results.
 * As specified in `PATCH /api/leagues/{league_id}/matches/{match_id}` response.
 */
export type MatchResultDto = Pick<Match, "id" | "status" | "home_score" | "away_score"> & {
  set_scores?: SetScores | null;
};

/**
 * QR code data payload for match details.
 * Used for mobile app scanning on match detail pages.
 * As specified in Feature 2: Match Detail Pages.
 */
export interface MatchQRData {
  league_uuid: string;
  match_uuid: string;
  teams: {
    home_team_id: string;
    away_team_id: string;
  };
}

/**
 * DTO for detailed match view with full context.
 * Extends MatchDto with league information and QR data.
 * As specified in `GET /api/matches/{match_id}`.
 */
export interface MatchDetailDto extends MatchDto {
  league: {
    id: string;
    name: string;
    season_name: string;
    user_id: string;
    is_public: boolean;
  };
  qr_code_data: MatchQRData;
}
// #endregion

// #region Standings DTOs
/**
 * A utility type to make all fields of the base Standing entity non-nullable.
 * The database view can have nulls for teams that haven't played, but the DTO assumes these are coalesced to 0.
 */
type NonNullableStanding = {
  [P in keyof Standing]: NonNullable<Standing[P]>;
};

/**
 * DTO for a single row in the league standings.
 * This is derived from the `league_standings` view but adds the team's name
 * and ensures that numeric properties are not null.
 * As specified in `GET /leagues/{league_id}/standings`.
 */
export type StandingDto = Omit<NonNullableStanding, "league_id"> & {
  team_name: string;
};

/**
 * ViewModel for displaying a single row in the league standings table.
 * Extends StandingDto with additional computed fields for the UI.
 */
export interface StandingViewModel {
  rank: number; // Position in the table (index + 1)
  team_id: string;
  team_name: string;
  matches_played: number;
  wins: number;
  losses: number;
  points: number;
  sets_won: number;
  sets_lost: number;
}
// #endregion
