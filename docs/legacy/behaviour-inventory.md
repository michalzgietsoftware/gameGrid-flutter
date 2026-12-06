# GameGrid legacy behaviour inventory

> Contract for the Flutter rewrite. Derived on 2026-12-06 by reading the old Astro/React project
> (`src/pages`, `src/pages/api`, `src/components`, `src/lib`, `src/middleware`, `supabase/migrations`, `e2e/`).
> Where the code and the docs disagree, **the code wins** and the disagreement is listed in
> [Section 9 - Quirks, bugs and open questions](#9-quirks-bugs-and-open-questions).
> Reference copies of the key old source files live in `docs/legacy/reference-code/`.
> Each heading below has a stable id (`SCR-*`, `TAB-*`, `DLG-*`, `API-*`, `DB-*`, `RULE-*`, `Q-*`) that specs link to.

## 0. How the old app worked (one paragraph)

Astro 5 SSR on Netlify. Pages are `.astro` files with React islands. The browser never talked to Supabase directly:
React islands called the app's own `/api/*` routes (`fetch` with cookies), and the routes called `src/lib/services/*`,
which used a server-side Supabase client (`@supabase/ssr`, httpOnly cookies, PKCE). The only direct server-side data
access from a page (not via `/api`) is `/matches/[id]` (`getMatchById`). The Flutter app has no `/api` layer:
**services in `lib/services/` call Supabase directly (PostgREST, RPC, Auth) and RLS is the only server-side guard**,
so every rule that the old API enforced in TypeScript (ownership checks, lifecycle checks, duplicate names) must be
re-checked for "was this enforced by RLS/DB, or only by the Node route?" (see section 8).

## 1. Route table

| Old route | Auth | Purpose | Flutter equivalent (planned path) |
|---|---|---|---|
| `/` | public; logged-in users are redirected to `/dashboard` (middleware) | Landing / hero | `/` |
| `/login` | public; logged-in redirected to `/dashboard` | Sign in | `/login` |
| `/register` | public; redirected to `/` if flag `auth.registerAccount` is off; logged-in redirected to `/dashboard` | Sign up | `/register` |
| `/reset-password` | public | Request reset email | `/reset-password` |
| `/update-password` | public (needs recovery session) | Set new password after email link | `/update-password` |
| `/profile` | protected (redirect `/login` or `/` when no session) | Account info + change password | `/profile` |
| `/dashboard` | protected | League list grouped by status | `/dashboard` |
| `/leagues/[league_id]` | protected, owner only | League detail: Teams / Schedule / Standings tabs | `/leagues/:leagueId` (+ `?tab=`) |
| `/matches/[match_id]` | **public** (middleware allows `/matches`), but page redirects to 404 when league is private and viewer is not owner | Match detail, QR for owner | `/matches/:matchId` |
| `/policies/volleyref`, `/policies/volleyref/pl` | public | Privacy policy of the *referee* mobile app (store listing URL!) | same paths (see spec on policy pages) |
| `/api-test` | protected | Developer playground for the API | not ported |
| `/api/**` | see section 6 | REST API | not ported (replaced by services) |

Middleware rules (`src/middleware/index.ts`): static assets bypass; builds a Supabase server client per request;
resolves the user from `Authorization: Bearer` (mobile, not ported) or the cookie session; `/` with a session redirects to
`/dashboard`; protected page without session redirects to `/` (not `/login`); API routes are never redirected (they return 401 themselves).
Unprotected prefixes: `/`, `/login`, `/register`, `/reset-password`, `/update-password`, `/matches`, `/policies`, `/api/auth/*`.

## 2. Screens

### SCR-LANDING `/`
Hero with title "GameGrid", value proposition "The easiest way to manage your volleyball league.", two CTAs: **Get Started**
(to `/register`) and **Sign In** (to `/login`). No top bar (`showHeader=false`). Document title "GameGrid - Manage Your Volleyball League".

### SCR-TOPBAR (all pages except landing and policies)
Logo link "GameGrid" to `/`. Unauthenticated: **Sign In** and **Sign Up** buttons. Authenticated: dropdown button showing the user's
email with label "My Account", item **Profile** (`/profile`), item **Logout** (POSTs `/api/auth/logout`, which signs out and redirects to `/`;
button shows "Logging out..." meanwhile).

### SCR-LOGIN `/login`
Fields: email, password. Client validation: valid email; password min 8 chars (server schema also min 8 - so a user whose password is shorter
than 8 cannot log in at all, see Q-10). On success redirect to `/dashboard`. Failure: any Supabase error is mapped to 401 "Invalid email or password"
(no distinction between wrong password and unconfirmed email). Links: reset password, register. Query param `?error=` (set by the auth callback) is shown.
Uses: Supabase Auth `signInWithPassword`.

### SCR-REGISTER `/register`
Fields: email, password, confirm password. Validation: email required + format; password required, min 8; confirm required; passwords must match.
Submit calls `signUp` with `emailRedirectTo = <origin>/api/auth/callback`. Success state (no redirect): "We sent a verification email to <email>.
Check your inbox and click the verification link to activate your account." + button "Go to Sign In". Errors: 409 "A user with this email address
already exists" (when the Supabase message contains "already registered"), 400 shows server message, else generic. Registration can be disabled by flag `auth.registerAccount`
(then the page redirects to `/`; all three environments have it enabled). DB trigger `on_auth_user_created` creates the `profiles` row (full_name = email local part).

### SCR-RESET `/reset-password`
Field: email. Calls `resetPasswordForEmail(email, redirectTo=<origin>/api/auth/callback?type=recovery)`. **Always returns the same success message**
(anti user-enumeration): "If an account with that email exists, we've sent a password reset link. The link will be active for 1 hour."

### SCR-UPDATE-PW `/update-password`
Landing page of the recovery link. The callback (`/api/auth/callback?type=recovery&code=...`) exchanges the PKCE code for a session and redirects here.
Fields: new password (min 8), confirm. Submit calls `updateUser({password})`. On 401/403: "Reset link has expired or is invalid. Please request a new password reset."
Success: confirmation + auto-redirect to login. In the "reset" flow the user stays signed in (no signOut).

### SCR-AUTH-CALLBACK `/api/auth/callback` (not a screen, but behaviour to replicate)
Query: `code`, `type` (`recovery` | `signup` | none), `error`, `error_description`. Error present: redirect `/login?error=<desc>`. Missing code: `/login?error=missing_code`.
Exchange failure: `/login?error=session_error`; no session: `/login?error=no_session`. `type=recovery` -> `/update-password`; otherwise (signup/other) -> `/dashboard`.

### SCR-PROFILE `/profile`
Two sidebar tabs (state only, no URL): **Profile** and **Change password**.
- Profile: card "Account Information" showing Email and User ID (monospace). No editing, no avatar, no `profiles.full_name` display.
- Change password: fields current password, new password (min 8), confirm (must match; field-level errors). Submit POSTs `/api/auth/update-password` with `old_password`:
  server verifies the old password by `signInWithPassword(user.email, old_password)`; wrong -> 401 "Current password is incorrect" (field error on current password, field cleared);
  success -> `updateUser`, then **`signOut`**, toast "Password changed successfully!" and redirect to `/login` after 3 s (action "Redirect now").
  Card text: "After changing your password, you will be logged out and redirected to the login page."

### SCR-DASHBOARD `/dashboard`
Header "Dashboard" + button **Create New League**. Data: `GET /api/leagues` -> leagues of the current user, **not archived** (`archived_at is null`), ordered `created_at desc`,
grouped into `planned` / `started` / `finished`. States: loading skeleton (`data-testid=league-grid-skeleton`), error card with Retry, empty state ("Create Your First League" CTA, text about adding teams / schedule / standings).
Layout depends on flag `league.lifecycle`: on -> three sections "Planned Leagues (n)", "Active Leagues (n)", "Finished Leagues (n)" (empty sections hidden); off -> one flat grid.
Query cache: staleTime 5 min, refetch on window focus in prod only.

League card (`LeagueCard`): whole card is a button -> `/leagues/:id` (Enter/Space too). Shows name, season name, status badge (only when lifecycle flag on; PLANNED outline, STARTED default, FINISHED secondary),
"Starts: <date>" (lifecycle flag on and start_date set; `PPP` date format). Action icons (stopPropagation): **Delete** (trash) only if status = PLANNED and flag `league.deleteLeague`;
**Archive** only if status in STARTED/FINISHED and flag `league.lifecycle`. After create/delete/archive the list is refetched/invalidated.

### DLG-CREATE-LEAGUE (dashboard)
Fields: League Name (required, max 100 per server), Season Name (required, max 100), Start Date (calendar popover; default = today; past days disabled; the time is forced to **18:00 local** then sent as ISO string),
checkbox **Public League** ("Public leagues can be viewed by anyone. Private leagues are only visible to you."). Client errors: "League name is required", "Season name is required", "Start date is required", "Start date cannot be in the past" (compares to start of today).
Server (`CreateLeagueSchema`): name 1..100, season_name 1..100, start_date ISO datetime, not before start of today, is_public default false. `POST /api/leagues` -> 201 + league DTO. Insert sets `user_id`, `created_by`, `updated_by` = current user, status defaults `PLANNED`, `version` 1.
Buttons "Cancel" / "Create League" ("Creating..."). Form resets on close. Test ids: `league-name-input`, `season-name-input`, `start-date-button`, `is-public-checkbox`, `create-league-submit`.

### DLG-DELETE-LEAGUE
Title with trash icon; "Are you sure you want to delete league "<name>"?" / "All associated data (teams, matches, results) will be permanently deleted." / "This operation cannot be undone." Confirm disabled while deleting.
Success toast `League "<name>" deleted successfully`; error toast titled "Delete Failed".

### DLG-ARCHIVE-LEAGUE
"Archive League" dialog with amber note; confirm sets `archived_at = now()`. Archived leagues vanish from the dashboard (no UI to list/restore them).

### SCR-LEAGUE `/leagues/[league_id]`
Loads league (`GET /api/leagues/:id`, owner only -> 404 "League not found." otherwise) and teams (`GET .../teams`) in parallel; loading and error states ("ErrorState").
Header: league name (h1), status badge (flag), season name, "Created: <date>", "Start Date: <date>" and "Finished: <date>" (only with lifecycle flag).
Tab bar with three tabs, default **Teams**; tab content is unmounted when not active (so Schedule and Standings refetch when you switch to them, subject to the 1-5 min stale times).
Dialog state: add / edit / delete team. Toasts: "Team added successfully!", "Team updated successfully!", "Team deleted successfully!", "Schedule generated! (N matches)" then switches to the Schedule tab.

### TAB-TEAMS
- Buttons: **Add team** (disabled unless league is PLANNED when lifecycle flag on; tooltip "Teams are frozen. League has started."), **Generate schedule** (enabled when `!lifecycle || (status==PLANNED && teams>=4)`; label "Generating..."; title "At least 4 teams are required (currently: N)"), info tooltip "Circle Method Algorithm ...".
- Messages: after generating, green "✓ Schedule generated successfully. (N meczów)" for 5 s or red "✗ <message>"; blue box "At least 4 teams are required (currently: N/4 teams)." when N in 1..3.
- List of team cards ordered by name (server `order name asc`), logo (if any) + name, **Edit** and **Delete** buttons disabled when frozen (tooltip as above). Empty state "No teams. Add the first team to start."
- Test ids: `add-team-button`, `generate-schedule-button`.

### DLG-ADD-TEAM / DLG-EDIT-TEAM
Fields: Team Name (required, trimmed, max 100), **Logo (URL)** (optional text, `type=url`; must be a valid URL or empty -> stored as null). **There is no image upload anywhere in the old app** (no storage bucket is used).
Duplicate name in the same league -> 409 -> field error "Team already exists" (match is case-sensitive exact `eq("name")`). Edit sends only changed fields; PATCH requires at least one of name/logo_url ("At least one field (name or logo_url) must be provided").
Buttons "Cancel" / "Save changes" ("Saving..."). Test ids `team-name-input`, `add-team-submit`.

### DLG-DELETE-TEAM
"Are you sure you want to delete team "<name>"?" / "The team will be anonymized, but all associated data (matches, results) will be preserved." The "delete" is **an update**: `name = "[Deleted Team] <old name>"`, `logo_url = null`. The team row remains and still appears in the team list, standings and matches (with the new name).

### TAB-SCHEDULE
`GET /api/leagues/:id/matches` (ordered `scheduled_at asc`, embedded `home_team`/`away_team` with id, name, logo_url). Empty: "Schedule will be available after generating the match calendar." / "No scheduled matches. Generate a schedule to display the matches."
Date-range filters "Date from" / "Date to" (date inputs defaulting to first match date and last match date + 1 day; filter is by calendar day, inclusive; empty result text "No matches in the selected date range. Change the filters to display the schedule.").
Each row (`data-testid=match-row`): date (pl-PL long format) and time (pl-PL HH:mm) at left, home logo + name, score `H:A` plus set list `25:20, 25:18, ...` when FINISHED else "vs", away name + logo, status pill **Planned** (blue) / **Finished** (green), and an arrow link to `/matches/:id` when flag `match.detailPages` is on (**off in production**). Clicking the row opens DLG-ADD-RESULT. Legend: Planned / Finished.
**Any match, including FINISHED ones, can be opened for result entry and the existing set scores are preloaded** (see Q-05).

### DLG-ADD-RESULT (set-by-set)
Title "Add match result", description "<home> vs <away>". Big live score preview `H - A` (sets won) with logos (or names). **Always five set rows** (Set 1..5), each with home and away integer inputs (digits only, clamped to 99), clear (X) per set, arrow indicator showing the set winner, "N of 5 sets entered".
- **Auto-fill on blur**: if only one side filled and the other empty: winning target = 25 (15 for set 5). Entered score >= target: nothing; entered < target-1: opponent = target; else (target-1) opponent = entered+2 (e.g. 24 -> 26 for the opponent).
- Once one team has 3 sets (`matchWon`), all inputs are disabled.
- Validation (`validateMatchScores`, see RULE-SETS) runs on every change; per-set error shown under the row unless that set's field is focused; form-level error shown after the first submit attempt. **Save is disabled until valid.**
- Submit sends `{home_score, away_score, set_scores:{sets:[...only filled sets]}}` where scores are derived from sets won. Toast "Match result saved successfully!"; on error toast with message and first field error as description. Test id `add-result-submit`.
- The dialog has **no "simple score only" mode** - the backend still accepts it (see API-MATCH-PATCH) and e2e has a "simple mode (backward compatibility)" test.

### TAB-STANDINGS
`GET /api/leagues/:id/standings`. Table columns `#`, Team, M (matches played), W, L, Pts, SW (sets won), SL (sets lost). States: loading (announced to screen readers "Loading standings data..."), error, empty ("StandingsEmptyState"), table (aria-live announcement "Standings loaded successfully. N teams displayed."). No live updates; refreshed via cache invalidation after a result is saved from the same page (`invalidateQueries(standings)` + league detail).

### SCR-MATCH `/matches/[match_id]`
Server-rendered. Loads the match with teams and league (`id, name, season_name, user_id, is_public`). Not found -> redirect `/404`. League private and viewer not owner -> redirect `/404` (deliberate; "avoid revealing that a private resource exists"). Owner = `session.user.id == league.user_id`.
Shows: link "<league name> - <season>" to `/leagues/:leagueId` (which is protected: anonymous viewers are bounced to `/`), two team blocks (logo or initial letter circle + name), centre: if FINISHED the score `H:A` + set chips `25:20`; else long date/time (`en-US`, weekday + date + HH:mm) and status text `SCHEDULED`. Document title "Match: <home> vs <away>".
**Owner only**: a QR code image (200 px, margin 2, error correction M) encoding JSON `{league_uuid, match_uuid, teams:{home_team_id, away_team_id}}` - intended to be scanned by the referee mobile app. Anonymous and non-owner viewers never get the QR.
Flag `match.detailPages` is off in production (the page itself still works if you know the URL; only the arrow link in the schedule is hidden).

### SCR-POLICY `/policies/volleyref` and `/policies/volleyref/pl`
Static GDPR privacy policy for the **VolleyRef mobile app** (the referee app), EN and PL with a language toggle, "Last updated: December 6, 2026". The mobile app's store listings probably point at this URL - it must keep working after cutover. Source: `docs/legacy/reference-code/policies-astro/`.

## 3. Cross-cutting UI behaviour
- Toasts (sonner) top-right with close button and rich colours for success/error.
- All dialogs close on overlay click / Esc; buttons are disabled while a request is in flight.
- Dates: `date-fns` `PPP` in cards/header, `pl-PL` formatting in the schedule list, `en-US` in match page. The UI language is **English** (a few Polish strings leak: "meczów", `pl-PL` dates). No i18n.
- Dark mode: Tailwind `dark:` classes exist on some elements, but no toggle exists (roadmap item).
- Accessibility: tabs use `role=tablist`, cards `role=button` with keyboard handling, live regions for standings, labelled inputs.

## 4. Validation rules (shared)
- RULE-STR: league name, season name, team name: required (after trim in UI), max 100 chars.
- RULE-PW: password min 8 characters (login, register, update, change). Change password additionally needs current password (required) and confirmation equality.
- RULE-EMAIL: zod `email()` format.
- RULE-LOGO: logo URL must be a valid absolute URL or null/empty.
- RULE-START: league `start_date` ISO datetime, not earlier than start of today (client uses local midnight; server uses server-local midnight).
- RULE-SCORE: final match score must be one of 3:0, 3:1, 3:2, 2:3, 1:3, 0:3 (API schema). `home_score`/`away_score` in 0..3.
- RULE-SETS: see below.

### RULE-SETS - set validation (ported from `setScoresValidator.ts`, `validators.ts`, DB trigger `validate_set_scores`)
Per set (index 0..4; the set at index 4 is the fifth set):
1. equal scores -> error "Scores must be different."
2. `winnerTarget = isFifthSet ? 15 : 25`; winner score < target -> "Winner must score at least {target} points."
3. lead < 2 -> "Winner must have at least a 2-point lead."
4. winner score > target and lead != 2 -> "When the winning score is above {target-1}, the point difference must be exactly 2."

Per match (UI validator): sets must be filled sequentially without gaps ("Sets must be filled sequentially without gaps."); both sides required in a started set ("Both scores must be filled."); nothing after a team reached 3 sets ("No score should be entered after the match is finished."); at least 3 filled sets ("At least 3 sets must be filled."); match must be finished ("The match is not finished yet. One team must win 3 sets."); sets won + lost must equal sets played.
The API schema uses `i === 4` for the fifth set, the DB trigger uses `index = 5 and total = 5`: equivalent.
DB trigger additionally: set scores 0..99, total sets 3..5, winner has exactly 3 sets and loser 0..2, set_scores consistent with `home_score/away_score` when both present. Violations raise a Postgres exception (surfaces as a generic 500 in the old app).

### RULE-POINTS - standings points (from `calculateMatchPoints` and the `league_standings` view)
Win 3:0 or 3:1 -> 3 pts; win 3:2 -> 2 pts; loss 2:3 -> 1 pt; loss 0:3 or 1:3 -> 0 pts. Wins/losses counted per finished match. `sets_won/sets_lost` are sums of `home_score/away_score` per team.

### RULE-SORT - standings sort (`sortStandings`, also inlined in `getLeagueStandings`)
1. points desc; 2. set ratio `sets_won / sets_lost` desc, with `sets_lost = 0` -> `Infinity` if sets_won > 0 else 0; 3. team name asc (`localeCompare`, locale-sensitive). Rank = 1-based index (ties get different ranks; no shared rank). No other tie-breakers (no head-to-head, no point ratio).

## 5. League lifecycle (RULE-LIFECYCLE)
States `PLANNED -> STARTED -> FINISHED` (enum `league_status`), plus orthogonal `archived_at` (soft delete) and `is_public`.
- Created as PLANNED with a `start_date` (required, NOT NULL after migration).
- **DB trigger `update_league_status_from_matches`** (after insert/update on `matches`, per row): PLANNED -> STARTED if `start_date <= now()` **or** any match of the league is FINISHED; STARTED -> FINISHED when the league has matches and none is SCHEDULED (sets `finished_at = now()`). Because it fires on insert, generating a schedule for a league whose `start_date` is already past flips it to STARTED immediately.
- **Daily cron** `transition-planned-leagues-to-started` (pg_cron 00:05 UTC) calls `transition_planned_leagues_to_started()`: PLANNED -> STARTED when `start_date <= current_date` and not archived. An Edge Function `transition-league-status` wraps the same RPC (manual trigger, service role).
- `leagues.version` increments on every update (trigger). RPC `transition_league_status_safe(p_league_id, p_expected_version, p_new_status, p_finished_at)` implements optimistic locking and returns `(success, new_version, error_message)`. **The old app never calls it and never reads `version`** (see Q-03).
- UI rules (service + components): teams can be added/edited/deleted only in PLANNED (if flag `league.lifecycle`); league can be **deleted only in PLANNED**, **archived only in STARTED/FINISHED** (archiving PLANNED -> 409 "Cannot archive a PLANNED league. Use delete instead."; deleting STARTED/FINISHED -> 409 "Cannot delete a STARTED or FINISHED league. Use archive instead to preserve match history."). The Generate-schedule button is enabled only in PLANNED with >= 4 teams.
- Feature flags (`src/features/flags.ts`, env var `PUBLIC_ENV_NAME` = `local` | `integration` | `prod`; unknown -> every flag false):

| Flag | local | integration | prod |
|---|---|---|---|
| `auth.registerAccount` | on | on | on |
| `league.deleteLeague` | on | on | on |
| `league.lifecycle` | on | on | **off** |
| `match.detailPages` | on | on | **off** |

With `league.lifecycle` off (prod!): no status badges, no start/finished dates, flat dashboard, team edits and schedule generation allowed in any status (client-side), `canDeleteLeague` returns true in the service (but the card still only shows Delete for PLANNED, and the archive button is hidden). See Q-01.

## 6. API endpoints (REST layer that Flutter does NOT port; each row says what replaces it)
Common: JSON; 401 `{message:"Unauthorized"}` without session; 400 `{message:"Validation failed", errors}` for zod failures; 404 for not-found-or-not-owner (existence of other users' leagues is never revealed); 409 for state conflicts; 500 `{message:"Internal Server Error"}`.

### API-AUTH-LOGIN `POST /api/auth/login` {email, password}
400 zod; 401 "Invalid email or password" for every Supabase error; 200 `{user:{id,email,email_confirmed_at},message:"Login successful"}`. Replaced by `supabase.auth.signInWithPassword`.

### API-AUTH-REGISTER `POST /api/auth/register` {email, password}
400 zod; 409 "User with this email already exists"; 400 other Supabase errors (message passthrough); 201 "Registration successful. Please check your email to verify your account." Replaced by `supabase.auth.signUp(emailRedirectTo)`.

### API-AUTH-RESET `POST /api/auth/reset-password` {email}
Always 200 with the anti-enumeration message (errors only logged). Replaced by `resetPasswordForEmail`.

### API-AUTH-UPDATE `POST /api/auth/update-password` {password, old_password?}
No user -> 401 "Reset link has expired or is invalid. Please request a new password reset." With `old_password`: re-authenticates, updates, **signs out**, 200. Without: updates only (recovery flow), 401/403 mapped to "expired" message, other errors 500. Replaced by `signInWithPassword` + `updateUser` + `signOut`.

### API-AUTH-LOGOUT `POST /api/auth/logout`
Sign out, redirect `/`. Replaced by `supabase.auth.signOut`.

### API-AUTH-CALLBACK `GET /api/auth/callback`
See SCR-AUTH-CALLBACK.

### API-AUTH-EXTERNAL `POST /api/auth/externalLogin`
Mobile bearer login with `X-API-Key`, rate limit 5/min. **NOT PORTED** (supabase_flutter authenticates natively). Same for the Bearer-token middleware path and `MOBILE_API_KEY`.

### API-LEAGUE-LIST `GET /api/leagues`
`leagues` where `user_id = me` and `archived_at is null`, columns `id, name, season_name, created_at, status, start_date, is_public`, order `created_at desc`, grouped in code by status. (A paged variant `getLeaguesForUser` exists but is unused.)

### API-LEAGUE-CREATE `POST /api/leagues`
See DLG-CREATE-LEAGUE. Response DTO: id, name, season_name, user_id, created_at, status, start_date, finished_at, is_public.

### API-LEAGUE-GET `GET /api/leagues/:id`
`leagues.select(*)` where `id` and `user_id = me`; not found -> 404. (Owner only: **public leagues of other users are NOT readable through the app**, although RLS would allow it.)

### API-LEAGUE-DELETE `DELETE /api/leagues/:id`
404 / 409 (state) / 204. Requires flag `league.deleteLeague`. DB cascade removes teams and matches (`on delete cascade` on `teams.league_id`, `matches.league_id`).

### API-LEAGUE-ARCHIVE `POST /api/leagues/:id/archive`
404 / 409 (PLANNED) / 204; sets `archived_at`.

### API-TEAM-LIST `GET /api/leagues/:id/teams`
Teams of owned league ordered by name; 404 when not owner.

### API-TEAM-ADD `POST /api/leagues/:id/teams` {name, logo_url?}
404 / 409 `LeagueStateError` ("Cannot add teams to a STARTED or FINISHED league.") / 409 duplicate name / 201 team. (Duplicate check = select then insert; there is **no unique constraint** in the DB, so two concurrent adds can create duplicates.)

### API-TEAM-PATCH `PATCH /api/leagues/:id/teams/:team_id` {name?, logo_url?}
State check ("Cannot update teams in a STARTED or FINISHED league."), duplicate check excluding itself, 200.

### API-TEAM-DELETE `DELETE /api/leagues/:id/teams/:team_id`
State check ("Cannot delete teams in a STARTED or FINISHED league."), anonymize, 204. (The route handler only maps `TeamNotFoundError` to 404; see Q-09.)

### API-SCHEDULE-GENERATE `POST /api/leagues/:id/schedule`
Preconditions: league owned (404); teams count >= 4 (409 `NotEnoughTeamsError`), <= 30 (409 `TooManyTeamsError`); no FINISHED match in the league (409 `ScheduleAlreadyStartedError` "Cannot regenerate schedule: league has finished matches."). **It does not check the league status** (only the UI does). Teams are ordered by `id` asc (not by name, not random) before pairing. Pairs generated by RULE-SCHEDULE; dates assigned by RULE-DATES; written by RPC `generate_league_schedule(p_league_id, p_matches jsonb)` (security definer, deletes all SCHEDULED matches of the league then inserts, atomic; returns `(success, matches_created, error_message)`). Response 201 `{message:"Schedule generated successfully.", matches_created}`. The RPC has **no ownership check inside** (it relies on the service; granted to `authenticated`): see Q-07.

### API-MATCH-LIST `GET /api/leagues/:id/matches?status=SCHEDULED|FINISHED`
Owner only; embedded teams; order `scheduled_at asc`.

### API-MATCH-PATCH `PATCH /api/leagues/:id/matches/:match_id` body `{home_score, away_score, set_scores?}`
Validates RULE-SCORE and (if present) set scores vs score; 404 league or match; update sets `status = FINISHED`, scores, and `set_scores` only when provided; returns `{id,status,home_score,away_score,set_scores}`. **No check that the match is still SCHEDULED, no check on league status** (Q-05). The DB trigger then recalculates league status.

### API-MATCH-GET `GET /api/matches/:id` (public)
Same payload as SCR-MATCH incl. `qr_code_data`. Visibility is enforced by RLS (anon: public leagues only) plus the page's explicit check.

### API-STANDINGS `GET /api/leagues/:id/standings`
Owner only; reads view `league_standings` filtered by `league_id`, joins team names (`"Unknown Team"` fallback), coalesces nulls to 0, sorts by RULE-SORT.

## 7. Database objects used by the app (all stay; schema is NOT migrated)
| Object | Notes |
|---|---|
| `profiles` (id = auth.users.id, full_name, avatar_url, audit cols) | created by trigger `on_auth_user_created`; the old UI never reads it. Own-row RLS only. |
| `leagues` (id, name, season_name, user_id, status, start_date, finished_at, archived_at, is_public, version, audit cols) | owner = `user_id`. |
| `teams` (id, league_id, name, logo_url) | no unique(league_id, name); FK `on delete cascade` from league. |
| `matches` (id, league_id, home_team_id, away_team_id, scheduled_at, status, home_score, away_score, set_scores jsonb) | `match_status` = SCHEDULED/FINISHED; team FKs have no cascade (reason why team "delete" anonymizes). |
| view `league_standings` (league_id, team_id, matches_played, wins, losses, points, sets_won, sets_lost) | aggregated in SQL; the app adds team names and sorting. |
| RPC `generate_league_schedule`, `transition_league_status_safe`, `transition_planned_leagues_to_started`, `anonymize_team` (unused: app renames with a different prefix) | |
| triggers: `validate_set_scores_trigger`, `trigger_update_league_status_on_match`, `trigger_increment_league_version`, `trigger_handle_profile_deletion` (reassigns leagues to archive user `00000000-0000-0000-0000-000000000002`), audit trigger | |
| cron job + Edge Function `transition-league-status` | |

### DB-RLS visibility matrix (effective after all migrations; verify with pgTAP before relying on it, see Q-06, Q-12)
| Table | anon | authenticated |
|---|---|---|
| leagues | SELECT where `is_public` | SELECT own **or** public (and rows owned by the archive user); INSERT/UPDATE/DELETE own only |
| teams | SELECT when parent league is public | SELECT own/public leagues' teams; write only in own leagues |
| matches | SELECT when parent league is public | same pattern as teams |
| profiles | none | own row only |

Consequence for Flutter: an authenticated user querying `leagues` without an `eq('user_id', me)` filter **also receives other people's public leagues**. All owner-scoped queries must keep the explicit `user_id` filter that the old services had.

## 8. Rules that lived only in the Node layer (must be re-implemented in services/controllers or moved to the DB)
1. Owner checks (`verifyLeagueOwnership`, `.eq("user_id", userId)`) - partly duplicated by RLS for writes, but *reads* of public leagues need the explicit filter.
2. League lifecycle gating of team changes and deletes (RLS does not know about status).
3. Duplicate team name check.
4. Schedule preconditions (4..30 teams, no finished matches) and date assignment (RULE-SCHEDULE/RULE-DATES).
5. Archive/delete state rules.
6. Result validation (RULE-SCORE/RULE-SETS) - the DB trigger covers set scores only when `set_scores` is present.
7. Standings name join and sorting.
8. Public/private page gate on `/matches/:id`.

### RULE-SCHEDULE - double round robin (`matchScheduler.service.ts`, circle method)
`teams` copied; if odd, append a `null` bye; `numRounds = n-1`; each round pairs `teams[i]` with `teams[n-1-i]` for `i < n/2`, skipping byes; **home/away flips by round parity**: even rounds (0,2,..) -> `home = teams[n-1-i], away = teams[i]`, odd rounds -> `home = teams[i], away = teams[n-1-i]`; after each round rotate: pop last element and insert at index 1. First leg = all rounds flattened; **second leg = the same list with home/away swapped** (order preserved). Total matches `n*(n-1)`: 4 teams -> 12, 6 -> 30. Needs >= 2 teams at algorithm level, >= 4 at service level, <= 30. Validations: array, non-empty string ids.

### RULE-DATES - match dates (`schedule.service.ts#assignScheduledDates`)
Match with index `i` (0-based in the flattened list) gets offset `i * 7` days: **one match per week**, not one round per week (so 12 matches span 12 weeks; the README says "every 7 days, Saturday 18:00"). Base: if league `start_date` is in the future: its date at **18:00 UTC**, plus offset; if `start_date` is in the past: next occurrence (today included when the weekday equals today's) of the same UTC weekday at 18:00 UTC, plus offset. Fallback (no start_date, legacy): next Saturday (1-7 days ahead) 18:00 UTC. All times are UTC `toISOString()`. See Q-04.

## 9. Quirks, bugs and open questions
| Id | Finding | Why it matters |
|---|---|---|
| Q-01 | Prod runs with `league.lifecycle=false` and `match.detailPages=false`. | Which behaviour is "parity": prod (no status UI) or local (full lifecycle)? Owner decision (spec S08). Recommendation: lifecycle ON (the DB drives status regardless of the flag). |
| Q-02 | **No public league page exists.** `/leagues/:id` and all `/api/leagues/*` are owner-only; `is_public` only affects `/matches/:id` (and RLS). The roadmap/README mention "public leagues feature (unauthenticated access to standings)" but no route implements it. | A "public league standings page" is a *new* screen, not parity. Specced as such. |
| Q-03 | `leagues.version` and `transition_league_status_safe` are never used by the old app. | The "optimistic concurrency" spec is new work; decide whether to adopt. |
| Q-04 | Match dates: one match per week (index*7), starting 18:00 UTC regardless of local zone. | Probably unintended; port as is for parity, decide on improving (one round per week?) separately. |
| Q-05 | Results are **not one-time**: PATCH has no status check, the dialog preloads existing set scores, RLS allows updates. The roadmap lists "edit submitted results" as future. | Decision: enforce one-time entry or keep parity. |
| Q-06 | View `league_standings` is created without `security_invoker`; Postgres views run with the owner's rights, which can bypass RLS (anon could read standings of private leagues). Old app always filtered via owner check in code. | Security review before any anonymous/public standings usage; fix with `security_invoker = true` (backend change). |
| Q-07 | RPC `generate_league_schedule` is `security definer` with no internal ownership check, granted to `authenticated`. Any logged-in user could call it with someone else's league id (deletes that league's SCHEDULED matches, inserts new ones). | Direct client calls make this exploitable; harden the function (check `auth.uid()` owns the league). |
| Q-08 | Team uniqueness has no DB constraint; "delete team" is a rename; `anonymize_team()` SQL function (prefix `Team_`) is unused. Anonymized teams still count in standings and in the 4-team minimum. | Keep behaviour; consider a constraint later. |
| Q-09 | In `teams/[team_id].ts` DELETE does not map `LeagueStateError` to 409 (PATCH does): a delete on a STARTED league would be 500. UI avoids it by disabling buttons. | Flutter maps the state error to a friendly message. |
| Q-10 | Login schema requires password min 8, so legacy accounts with shorter passwords can never sign in. | Flutter should not pre-validate password length on **login**. Owner decision; recommended. |
| Q-11 | Middleware redirects unauthenticated users to `/` (landing), not `/login`; `/profile` itself redirects to `/login`. | Flutter: single rule (redirect to `/login` with return path) - small deliberate change. |
| Q-12 | The lifecycle migration dropped a `leagues` SELECT policy by a name that did not exist, so the older own-leagues policy and the new "own or public" policy coexist (permissive policies OR together; same result). Rows owned by the archive user are readable by every authenticated user. | pgTAP tests should pin the real behaviour. |
| Q-13 | Standings sort uses `localeCompare` (ICU); Dart `compareTo` is code-unit order. | Specify case-insensitive comparison and document the difference in tests. |
| Q-14 | Dead/obsolete: `anonymize_team`, `api-test` page, `getLeaguesForUser` pagination, `externalLogin`, Bearer middleware. | Not ported. |
| Q-15 | Polish strings in the English UI ("meczów", pl-PL dates) and `en-US` dates on the match page. | Flutter uses l10n + `intl` for everything. |
| Q-16 | Email verification and recovery links redirect to `<origin>/api/auth/callback`. The Supabase Auth redirect allow-list must gain the Flutter web origin and the mobile deep link. | Auth and cutover specs. |
| Q-17 | The privacy policy pages for the referee app live in this web app. | Must be preserved at the same URLs (S46). |

## 10. E2E coverage in the old project (what "parity" was verified by)
`e2e/*.spec.ts` (Playwright): full flow (login -> create league -> 4 teams -> schedule (12 matches) -> results -> standings), comprehensive flow (sorted standings, updated stats), set scoring (simple mode, valid 3:0, 3:2 tie-break, mismatch), schedule minimum teams (button disabled with 3 teams; 12 matches with 4), delete league (button, dialog, confirm, toast, disabled while deleting, multiple deletes), concurrent operations, change password (success + forced re-login, wrong old password, mismatch, too short, required), public/private match visibility for anonymous users (public sees `SCHEDULED`; private is redirected away), unauthorized access to another user's league. Reference copies in `docs/legacy/reference-code/e2e/`.
