/**
 * Custom error thrown when a league is not found or the user does not have permission to access it.
 * This allows the API layer to distinguish this specific error and return a 404 status code.
 */
export class LeagueNotFoundError extends Error {
  leagueId?: string;

  constructor(leagueId?: string) {
    const message = leagueId
      ? `League with ID ${leagueId} not found or user does not have access.`
      : "League not found or user does not have access.";
    super(message);
    this.name = "LeagueNotFoundError";
    this.leagueId = leagueId;
  }
}

/**
 * Custom error thrown when attempting to add a team with a name that already exists in the league.
 * This allows the API layer to distinguish this specific error and return a 409 Conflict status code.
 */
export class TeamAlreadyExistsError extends Error {
  constructor(teamName: string) {
    super(`A team with the name "${teamName}" already exists in this league.`);
    this.name = "TeamAlreadyExistsError";
  }
}

/**
 * Custom error thrown when a team is not found or the user does not have permission to access it.
 * This allows the API layer to distinguish this specific error and return a 404 status code.
 */
export class TeamNotFoundError extends Error {
  constructor(message = "Team not found or user does not have access.") {
    super(message);
    this.name = "TeamNotFoundError";
  }
}

/**
 * Custom error thrown when a match is not found or the user does not have permission to access it.
 * This allows the API layer to distinguish this specific error and return a 404 status code.
 */
export class MatchNotFoundError extends Error {
  constructor(message = "Match not found or user does not have access.") {
    super(message);
    this.name = "MatchNotFoundError";
  }
}

/**
 * Custom error thrown when a league does not have enough teams to generate a schedule.
 * Minimum 4 teams are required for a double round-robin schedule.
 * This allows the API layer to distinguish this specific error and return a 409 Conflict status code.
 */
export class NotEnoughTeamsError extends Error {
  teamCount: number;

  constructor(teamCount: number) {
    super(`League has ${teamCount} team(s). Minimum 4 teams are required to generate a schedule.`);
    this.name = "NotEnoughTeamsError";
    this.teamCount = teamCount;
  }
}

/**
 * Custom error thrown when a league has too many teams to generate a schedule.
 * Maximum 30 teams are supported for performance reasons.
 * This allows the API layer to distinguish this specific error and return a 409 Conflict status code.
 */
export class TooManyTeamsError extends Error {
  teamCount: number;

  constructor(teamCount: number) {
    super(`League has ${teamCount} team(s). Maximum 30 teams are supported to generate a schedule.`);
    this.name = "TooManyTeamsError";
    this.teamCount = teamCount;
  }
}

/**
 * Custom error thrown when required parameters are missing or invalid.
 * This allows the API layer to distinguish this specific error and return a 400 Bad Request status code.
 */
export class InvalidParameterError extends Error {
  constructor(parameterName: string) {
    super(`Invalid or missing parameter: ${parameterName}`);
    this.name = "InvalidParameterError";
  }
}

/**
 * Custom error thrown when an action is attempted on a feature that is disabled by a feature flag.
 * This allows the API layer to distinguish this specific error and return a 403 Forbidden status code.
 */
export class FeatureDisabledError extends Error {
  constructor(featureName: string) {
    super(`The feature "${featureName}" is currently disabled.`);
    this.name = "FeatureDisabledError";
  }
}

/**
 * Custom error thrown when attempting to regenerate a schedule with finished matches.
 * This allows the API layer to distinguish this specific error and return a 409 Conflict status code.
 */
export class ScheduleAlreadyStartedError extends Error {
  constructor() {
    super("Cannot regenerate schedule: league has finished matches.");
    this.name = "ScheduleAlreadyStartedError";
  }
}

/**
 * Custom error thrown when attempting an operation that is not allowed in the current league state.
 * For example: trying to delete a STARTED league, or adding teams to a STARTED league.
 * This allows the API layer to distinguish this specific error and return a 409 Conflict status code.
 */
export class LeagueStateError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "LeagueStateError";
  }
}
