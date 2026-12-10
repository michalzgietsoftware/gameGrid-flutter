# REST API Plan

## 1. Resources

- **League**: Represents a sports league for a specific season. Corresponds to the `leagues` table.
- **Team**: Represents a team within a league. Corresponds to the `teams` table.
- **Match**: Represents a single scheduled game. Corresponds to the `matches` table.
- **Schedule**: A virtual resource representing the collection of matches for a league, generated via a business logic process.
- **Standings**: A read-only, calculated resource representing the league table. Corresponds to the `league_standings` view.

## 2. Endpoints

All endpoints are prefixed with `/api`. All protected endpoints require a valid Supabase JWT in the `Authorization: Bearer <token>` header.

---

### Leagues

#### Get User's Leagues

- **Method**: `GET`
- **Path**: `/leagues`
- **Description**: Retrieves a list of all leagues owned by the authenticated user.
- **Query Parameters**:
  - `page` (number, optional, default: 1): For pagination.
  - `page_size` (number, optional, default: 20): For pagination.
  - `sort_by` (string, optional): Field to sort by (e.g., 'name', 'created_at').
  - `order` (string, optional, default: 'asc'): Sort order ('asc' or 'desc').
- **Response Payload (JSON)**:
  ```json
  {
    "data": [
      {
        "id": "uuid",
        "name": "SuperLiga",
        "season_name": "2025/2026",
        "created_at": "timestamp"
      }
    ],
    "pagination": {
      "page": 1,
      "page_size": 20,
      "total": 5
    }
  }
  ```
- **Success Codes**: `200 OK`
- **Error Codes**: `401 Unauthorized`

#### Create a New League

- **Method**: `POST`
- **Path**: `/leagues`
- **Description**: Creates a new league for the authenticated user.
- **Request Payload (JSON)**:
  ```json
  {
    "name": "SuperLiga",
    "season_name": "2025/2026"
  }
  ```
- **Response Payload (JSON)**:
  ```json
  {
    "id": "uuid",
    "name": "SuperLiga",
    "season_name": "2025/2026",
    "user_id": "uuid",
    "created_at": "timestamp"
  }
  ```
- **Success Codes**: `201 Created`
- **Error Codes**:
  - `400 Bad Request`: If `name` or `season_name` are missing.
  - `401 Unauthorized`

#### Delete a League

- **Method**: `DELETE`
- **Path**: `/leagues/{league_id}`
- **Description**: Deletes a league and all associated data (teams, matches).
- **Response Payload**: Empty
- **Success Codes**: `204 No Content`
- **Error Codes**:
  - `401 Unauthorized`
  - `404 Not Found`: If the league does not exist or the user does not have access.

---

### Teams

#### Get Teams in a League

- **Method**: `GET`
- **Path**: `/leagues/{league_id}/teams`
- **Description**: Retrieves a list of all teams in a specific league.
- **Response Payload (JSON)**:
  ```json
  [
    {
      "id": "uuid",
      "name": "Team Alpha",
      "logo_url": "url"
    }
  ]
  ```
- **Success Codes**: `200 OK`
- **Error Codes**:
  - `401 Unauthorized`
  - `404 Not Found`: If the league does not exist or the user does not have access.

#### Add a Team to a League

- **Method**: `POST`
- **Path**: `/leagues/{league_id}/teams`
- **Description**: Adds a new team to a specific league.
- **Request Payload (JSON)**:
  ```json
  {
    "name": "Team Bravo",
    "logo_url": "url"
  }
  ```
- **Response Payload (JSON)**:
  ```json
  {
    "id": "uuid",
    "league_id": "uuid",
    "name": "Team Bravo",
    "logo_url": "url"
  }
  ```
- **Success Codes**: `201 Created`
- **Error Codes**:
  - `400 Bad Request`: If `name` is missing.
  - `401 Unauthorized`
  - `404 Not Found`: If the league does not exist or the user does not have access.

#### Update a Team

- **Method**: `PATCH`
- **Path**: `/leagues/{league_id}/teams/{team_id}`
- **Description**: Updates a team's details (e.g., name or logo).
- **Request Payload (JSON)**:
  ```json
  {
    "name": "Team Charlie",
    "logo_url": "new_url"
  }
  ```
- **Response Payload (JSON)**:
  ```json
  {
    "id": "uuid",
    "name": "Team Charlie",
    "logo_url": "new_url"
  }
  ```
- **Success Codes**: `200 OK`
- **Error Codes**:
  - `401 Unauthorized`
  - `404 Not Found`: If the team does not exist or the user does not have access.

#### Delete a Team

- **Method**: `DELETE`
- **Path**: `/leagues/{league_id}/teams/{team_id}`
- **Description**: Deletes a team from a league.
- **Response Payload**: Empty
- **Success Codes**: `204 No Content`
- **Error Codes**:
  - `401 Unauthorized`
  - `404 Not Found`: If the team does not exist or the user does not have access.

---

### Schedule & Matches

#### Generate League Schedule

- **Method**: `POST`
- **Path**: `/leagues/{league_id}/schedule`
- **Description**: Triggers the round-robin algorithm to generate all matches for the league. Deletes any existing 'SCHEDULED' matches before creating new ones.
- **Request Payload**: Empty
- **Response Payload (JSON)**:
  ```json
  {
    "message": "Schedule generated successfully.",
    "matches_created": 30
  }
  ```
- **Success Codes**: `201 Created`
- **Error Codes**:
  - `401 Unauthorized`
  - `404 Not Found`: If the league does not exist or the user does not have access.
  - `409 Conflict`: If the league has fewer than 4 teams.

#### Get League Matches

- **Method**: `GET`
- **Path**: `/leagues/{league_id}/matches`
- **Description**: Retrieves a list of all matches for a specific league.
- **Query Parameters**:
  - `status` ('SCHEDULED' | 'FINISHED', optional): Filter matches by status.
- **Response Payload (JSON)**:
  ```json
  [
    {
      "id": "uuid",
      "scheduled_at": "timestamp",
      "status": "SCHEDULED",
      "home_team": { "id": "uuid", "name": "Team Alpha" },
      "away_team": { "id": "uuid", "name": "Team Bravo" },
      "home_score": null,
      "away_score": null
    }
  ]
  ```
- **Success Codes**: `200 OK`
- **Error Codes**:
  - `401 Unauthorized`
  - `404 Not Found`: If the league does not exist or the user does not have access.

#### Add a Match Result

- **Method**: `PATCH`
- **Path**: `/matches/{match_id}`
- **Description**: Adds a score to a finished match and updates its status.
- **Request Payload (JSON)**:
  ```json
  {
    "home_score": 3,
    "away_score": 1
  }
  ```
- **Response Payload (JSON)**:
  ```json
  {
    "id": "uuid",
    "status": "FINISHED",
    "home_score": 3,
    "away_score": 1,
    "...other_match_details"
  }
  ```
- **Success Codes**: `200 OK`
- **Error Codes**:
  - `400 Bad Request`: If scores are invalid (e.g., not a valid volleyball result).
  - `401 Unauthorized`
  - `404 Not Found`: If the match does not exist or the user does not have access.
  - `409 Conflict`: If a result has already been submitted for this match.

---

### Standings

#### Get League Standings

- **Method**: `GET`
- **Path**: `/leagues/{league_id}/standings`
- **Description**: Retrieves the calculated league table/standings. The list is pre-sorted by points, then set ratio, then team name.
- **Response Payload (JSON)**:
  ```json
  [
    {
      "team_id": "uuid",
      "team_name": "Team Alpha",
      "matches_played": 5,
      "wins": 4,
      "losses": 1,
      "points": 12,
      "sets_won": 14,
      "sets_lost": 5
    }
  ]
  ```
- **Success Codes**: `200 OK`
- **Error Codes**:
  - `401 Unauthorized`
  - `404 Not Found`: If the league does not exist or the user does not have access.

## 3. Authentication and Authorization

- **Authentication**: The API uses **Supabase Auth**. Clients must obtain a JWT upon login and send it with every request to protected endpoints in the `Authorization` header as a Bearer token (`Authorization: Bearer <SUPABASE_JWT>`).

- **Authorization**: Authorization is primarily handled at the database level using **PostgreSQL Row Level Security (RLS)** as defined in the `db-plan.md`. API requests are executed with the user's role and ID, and the database automatically enforces policies ensuring that users can only view or modify their own data. The API layer does not need to re-implement this core authorization logic.

## 4. Validation and Business Logic

- **Validation**:
  - **Payloads**: The API validates incoming request bodies for required fields (e.g., `name` for leagues/teams) and correct data types.
  - **Match Scores**: The `PATCH /matches/{match_id}` endpoint validates that the provided scores are one of the allowed combinations for volleyball (3:0, 3:1, 3:2, 2:3, 1:3, 0:3).
  - **Business Rules**: The `POST /leagues/{league_id}/schedule` endpoint validates that the league has a minimum of 4 teams before generation.

- **Business Logic**:
  - **Schedule Generation**: The complex round-robin algorithm is encapsulated within the `POST /leagues/{league_id}/schedule` endpoint. It calculates all pairings, assigns dates, and creates the `matches` records in a single transaction.
  - **Standings Calculation**: This logic is implemented in the `league_standings` PostgreSQL VIEW. The `GET /leagues/{league_id}/standings` endpoint is a simple, performant query against this view, offloading the computational work to the database.
