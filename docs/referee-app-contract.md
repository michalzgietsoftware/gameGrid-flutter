# GameGrid to VolleyRef contract

**For:** the VolleyRef referee app (`refereeApp` repository). **Owner spec:** S86 (`specification/2026-12-08_0950-referee-app-link-contract.md`). **v0.9.0 update:** S111 (`specification/2026-12-09_1425-referee-app-contract-v3.md`). **v0.9.1 update:** S137 (account roles, decision 0023). **v0.10.0 update:** S158 (match rules, `specification/2026-12-29_1127-match-rules-schema-and-contract.md`).
**Source of truth:** the migrations `supabase/migrations/20261208140000_referee_link_schema.sql` to `20261208150200_referee_link_fixes2.sql`, and for GameGrid v0.9.0 the migrations `20261222100000_referee_role_and_assignment_states.sql` to `20261222190000_match_statistics.sql`, and for v0.9.1 `20261228100000_account_role_values.sql` and `20261228100100_account_roles.sql`, and for v0.10.0 `20261231100100_match_rules.sql` (changelog in section 10).
If this page and the SQL disagree, the SQL wins; open an issue in GameGrid. The error texts of sections 3 and 7 are checked against the migrations by `test/contract/referee_rpc_errors_test.dart` (vectors: `test/contract/referee_rpc_errors_vectors.json`).

Both apps use ONE Supabase project and its Auth users. The referee app calls the RPCs below directly with the
publishable (anon) key and the signed-in user's JWT. There is no Edge Function, no service-role key and no
GameGrid server code in between. The referee app must never contain a service-role key.

**Identity.** The referee app signs in only with GameGrid (Supabase Auth) accounts. Firebase Auth is not an identity; Firebase stays in VolleyRef only for live shares. Decisions: [0010](decisions/0010-referee-app-identity-complete-switch.md) (2026-12-06, S66, complete switch to Supabase Auth) and [0020](decisions/0020-smyle-identity-provider.md) (2026-12-17: GameGrid is the SMYLE identity provider; VolleyRef signs in directly with e-mail and password; account flows are contract v1 in [referee-integration-guide.md](referee-integration-guide.md) section 1a). The referee-app side is the thread [Referee app moves identity to Supabase Auth](../specification/roadmap.md#cross-project-thread-referee-app-moves-identity-to-supabase-auth-gamegrid), superseded by 0020 for the bridge options.
Auth settings (redirect scheme, token lifetime, refresh rotation, rate limits): `docs/auth-redirect-urls.md`, section "Referee app (VolleyRef)" (S76).

## 1. Referee QR (payload version 2)

GameGrid shows this URL to the league owner as a QR code while the match is scheduled and not started:

```
https://<SITE_URL>/referee/<match_uuid>#t=<token>&v=2
```

| Part | Meaning |
|---|---|
| `<SITE_URL>` | the GameGrid site of the environment (build-time value; the final domain is an open question, Q-S86-12) |
| `<match_uuid>` | the GameGrid match id (public, not a secret) |
| `#t=<token>` | claim token: 16 random bytes, base64url without padding (22 characters). Sent only in the URL fragment: browsers never send it to a server |
| `v=2` | payload version |

Rules for the app:

- Path `/referee/<uuid>` is an Android App Link and iOS Universal Link. The intent filter needs `autoVerify`.
- Parse the fragment yourself. Reject any `v` other than `2` with an "update the app" message. Reject a malformed uuid
  or an empty token before calling the backend.
- Shared test vectors (committed in both repositories): `test/contract/referee_link_v2_vectors.json` in GameGrid.
  The `invalidTokens` list must be rejected by the parser.
- Without the app, the link opens the static page `web/referee/index.html`, which offers the store links and the
  custom-scheme button `volleyref://referee/<match_uuid>?t=<token>` (no `v` parameter in that scheme URL, as in S86).
  The app must accept that custom form too, with the same token rules.
- Version 1 (`{"league_uuid":...,"match_uuid":...,"teams":{...}}` JSON) is no longer shown by GameGrid. VolleyRef never
  shipped a scanner for it (decision `docs/decisions/0015-referee-qr-v2-link-and-claim-token.md`).

## 2. Calling the RPCs

```
POST {SUPABASE_URL}/rest/v1/rpc/<function name>
apikey: <anon key>
Authorization: Bearer <user access token>
Content-Type: application/json
Body: {"p_match_id": "...", ...}   (argument names exactly as in the table)
```

- Every function is `security definer`. Most use `search_path = public`; the statistics RPCs of section 3.8 use an empty
  `search_path` and fully qualified names. The execute privilege is granted to `authenticated` only. The function checks
  `auth.uid()` first and re-checks the role, assignment or ownership on the match row on every call. A revoked or
  aborted assignment stops all writes at once, and a pending (not yet confirmed) referee cannot write at all.
- Errors: a raised error carries its text in `message` (the table lists the texts). The HTTP status depends on
  PostgREST (a raised `P0001` is typically 400, `42501` typically 403); match on `message`, not on the status.
  A call without a session (anon role) has no execute privilege and fails with the generic Postgres text
  "permission denied for function ..." (`42501`), not with one of our identifiers; do not rely on the text.
  `42501` is shared by `not_authenticated`, `not_match_referee`, `not_league_owner` and the other 42501 identifiers of
  the table, so the code alone does not tell them apart: map by the identifier in `message` first, and treat a `42501`
  whose message is none of them as "not signed in". An expired access token never reaches SQL: PostgREST answers
  HTTP 401 with code `PGRST301` ("JWT expired"). The client refreshes the session once and retries the call; if the
  retry fails again it signs the user out.
  `not_authenticated` is raised only when the role is `authenticated` but `auth.uid()` is null (not expected in practice).
  `claim_match_referee` RETURNS an `error` key instead of raising (`invalid_or_expired_claim`, `referee_role_required`).
  Check that key on every claim.
- JSON arguments: a `p_live` object with integer fields only (see `push_match_live`). Integers with a decimal part
  (`25.0`) or a sign are rejected.

## 3. RPCs

Each row lists the callers, the success result and every error message a caller can see. Errors marked *raised*
use SQLSTATE `P0001` unless shown as `42501`. "Returned" means a JSON value, not an exception.

| RPC and arguments | Caller | Success result | Errors |
|---|---|---|---|
| `claim_match_referee(p_match_id uuid, p_token text)` | signed-in user with the referee role (3.6) | match header (3.1); returned `{"error":"invalid_or_expired_claim"}` or `{"error":"referee_role_required"}` | `not_authenticated` (42501); `claim_rate_limited`; `match_finished`; `match_already_has_referee`; returned: `invalid_or_expired_claim`, `referee_role_required` |
| `respond_match_referee(p_match_id uuid, p_accept boolean)` | the assigned user | the assignment row (3.6) | `not_authenticated` (42501); `invalid_argument` (`p_accept` null); `not_match_referee` (42501); `match_already_started`; `assignment_not_pending` |
| `set_referee_capability(p_on boolean)` | any signed-in user | nothing (`void`) | `not_authenticated` (42501); `invalid_argument` (`p_on` null); `role_granted_by_admin` (raised, `p_on` true: the referee role is granted by the GameGrid administrator, S137) |
| `start_match(p_match_id uuid, p_home_is_team_a boolean)` | CONFIRMED referee | live row (section 4), `rev` 0 | `not_authenticated` (42501); `not_match_referee` (42501); `match_finished`; `match_already_started`; `invalid_live_payload` (`p_home_is_team_a` null) |
| `push_match_live(p_match_id uuid, p_rev integer, p_live jsonb)` | CONFIRMED referee | the stored live row | `not_authenticated` (42501); `not_match_referee` (42501); `match_finished`; `match_not_started`; `result_pending`; `result_rejected`; `invalid_live_payload` |
| `submit_match_result(p_match_id uuid, p_home_score smallint, p_away_score smallint, p_set_scores jsonb)` | CONFIRMED referee | `{"status":"pending_approval"}` (jsonb, 3.4) | `not_authenticated` (42501); `not_match_referee` (42501); `match_finished`; `match_not_started`; `invalid_result`; `result_pending`; `result_rejected`; the set-rule messages (3.4) |
| `set_match_stats_status(p_match_id uuid, p_status text)` | CONFIRMED referee, or statistician of the home or away team | nothing (`void`) | `not_authenticated` (42501); `not_match_participant` (42501); `invalid_stats_status`; `stats_status_window_closed` |
| `my_assigned_matches()` | any signed-in user | one row per pending or confirmed assignment of an unfinished match, with `rules` (3.6, 3.9) | `not_authenticated` (42501) |
| `get_match_rules(p_match_id uuid)` | CONFIRMED referee, league owner or admin | the effective rules, jsonb (3.9) | `not_authenticated` (42501); `not_match_referee` (42501) |
| `my_referee_assignments()` | any signed-in user | the same assignments with other column names (3.6) | `not_authenticated` (42501) |
| `my_match_access(p_match_id uuid)` | any signed-in user | jsonb (3.7) | `not_authenticated` (42501) |
| `get_match_statistics(p_match_id uuid, p_team_id uuid)` | statistician, manager or grantee of that entry (3.8) | `{format_version, rev, payload, updated_at}` or `null` | `not_authenticated` (42501); `not_authorised_for_statistics` (42501) |
| `submit_match_statistics(p_match_id uuid, p_team_id uuid, p_format_version smallint, p_rev integer, p_payload jsonb)` | statistician of `p_team_id` | the stored row, as `get_match_statistics` (3.8) | `not_authenticated` (42501); `not_match_statistician` (42501); `match_not_started`; `stats_window_closed`; `invalid_statistics_payload` |
| `my_statistician_matches()` | any signed-in user | one row per statistician entry of an unfinished match (3.8) | `not_authenticated` (42501) |
| `create_referee_invite(p_match_id uuid)` | league owner or admin (GameGrid only) | `{"token": "<22 chars>", "expires_at": "<timestamptz>"}` (token returned once) | `not_authenticated` (42501); `not_league_owner` (42501); `match_finished`; `match_already_started` |
| `abort_live_match(p_match_id uuid)` | league owner or admin (GameGrid only) | nothing (`void`) | `not_authenticated` (42501); `not_league_owner` (42501); `match_finished`; `match_not_started`; `result_pending` |
| `assign_match_referee(p_match_id uuid, p_referee_user_id uuid)` | league owner or admin (GameGrid only) | the assignment row (jsonb, 3.6) | `not_authenticated` (42501); `not_league_admin` (42501); `match_finished`; `match_already_started`; `not_a_referee`; `match_already_has_referee` |
| `unassign_match_referee(p_match_id uuid)` | league owner or admin (GameGrid only) | the assignment row (jsonb, 3.6) | `not_authenticated` (42501); `not_league_admin` (42501); `match_is_live`; `no_active_referee` |
| `approve_match_result(p_match_id uuid)` | league owner or admin (GameGrid only) | nothing (`void`) | `not_authenticated` (42501); `not_league_admin` (42501); `result_not_pending` |
| `reject_match_result(p_match_id uuid, p_reason text)` | league owner or admin (GameGrid only) | nothing (`void`) | `not_authenticated` (42501); `not_league_admin` (42501); `result_not_pending`; `invalid_reject_reason` |

GameGrid-only, not part of this contract: the rows marked "GameGrid only", and the statistics access grants
`grant_statistics_access`, `revoke_statistics_access` and `list_statistics_access` (team statisticians, managers and the
league side, S110 and S112). The referee app calls the other rows.

### 3.1 `claim_match_referee`

- Success: `{"match_id", "league_id", "league_name", "scheduled_at", "home": {"id", "name"}, "away": {"id", "name"}, "status", "rules"}`.
  `status` is `SCHEDULED` or `FINISHED`. `rules` is the effective match rules object (3.9), also on the repeat claim.
- Caller without the referee role (S63): the call **returns** `{"error":"referee_role_required"}` before the token is
  checked. No attempt is recorded and the call does not use up the token, but the
  token is not checked either: it may already be invalid, or expire or be revoked before the next claim. VolleyRef tells the user to ask the GameGrid
  administrator, who grants the role (S137, section 3.6), and then claims again. A claim never grants the role.
- Invalid token (wrong, unknown, expired, revoked, already claimed by someone else):
  the call **returns** `{"error":"invalid_or_expired_claim"}`. It does NOT raise, so the failed attempt is recorded. If the match does not exist, the same error is returned without an
  attempt record (there is no match to attach it to).
  **Check the `error` key on every claim.** The same value covers every cause, on purpose.
- A successful claim makes the caller a CONFIRMED referee at once (no owner step; the QR code is the owner's assignment).
- Same user claiming again while still confirmed: returns the header again (idempotent). A repeat claim skips the
  finished check, so after the result was approved it returns the header with `status` `FINISHED` instead of raising.
  The first claim of a finished match raises `match_finished` (after the token check; a wrong token still returns
  `invalid_or_expired_claim`). A repeat claim after the owner aborted the match or removed the assignment is no longer
  idempotent: the confirmed assignment is gone, so the call returns `invalid_or_expired_claim` and records an attempt.
  Check `status` of the header: on `FINISHED` the app opens the match read-only and does not start or push.
- Rate limit: 5 failed attempts by one user on one match within 10 minutes. The 6th call raises `claim_rate_limited`
  before the token is checked. Parallel bursts can slightly exceed 5 (known, accepted: 128-bit tokens).
- A second active referee for the same match raises `match_already_has_referee` (one active referee per match, Q-S86-6).

### 3.2 `start_match`

- Caller must be a CONFIRMED referee. A pending referee (assigned, not yet accepted) gets `not_match_referee`, so the
  assignment must be accepted first (3.6).
- Creates the `match_live` row with `rev = 0`, `current_set = 1`, all points and sets 0, `completed_sets = []`,
  `serving = null`, and `home_is_team_a = p_home_is_team_a`. Sets `matches.started_at` and `started_by`.
- Pick `p_home_is_team_a` so that VolleyRef team A equals GameGrid home when true (the referee app labels A = home
  at claim time, see section 5).
- Freezes the effective match rules (section 3.9) on the match: later changes to the league rules do not affect it.

### 3.3 `push_match_live`

Caller must be a CONFIRMED referee. `p_live` (all keys are required except `serving`; `completed_sets` is an empty array before the first set ends):

| Key | Type and range |
|---|---|
| `current_set` | integer 1..(2n-1), n = `sets_to_win` of the match rules (5 by default for n = 3) |
| `home_points`, `away_points` | integer 0..99 (points of the current set) |
| `home_sets`, `away_sets` | integer 0..n (n = `sets_to_win`, 3 by default) |
| `serving` | `"home"`, `"away"` or `null` (optional) |
| `completed_sets` | array of `{"home": 0..99, "away": 0..99}` objects with exactly these two keys |

Length rule of `completed_sets` (checked by the server):

- `current_set - 1` entries while play goes on, or
- `current_set` entries when one side has n sets (3 by default; the final state before `submit_match_result`).

Note the different shape from `set_scores` (section 3.4): here it is a plain array.

- `serving` may be `null` or left out at any point of the match; any other value than `"home"` or `"away"` raises
  `invalid_live_payload`.
- `p_rev` is an integer 0..1000000. The row changes only when `p_rev` is GREATER than the stored `rev`. A stale or equal
  `rev` returns the stored row and raises nothing, so a retry after reconnect is safe. Undo is a normal push with a
  higher `rev`. Because nothing is raised, the client must compare `rev` in the returned row with the `rev` it sent: a
  higher stored `rev` means the push was not applied. The payload is validated before the `rev` comparison, so an
  out-of-range payload raises `invalid_live_payload` even when its `rev` is stale.
- Success returns the stored `match_live` row (section 4).
- A final push (the state with n sets for one side, n = `sets_to_win`, 3 by default) before `submit_match_result` is best effort: the submit does not
  read `match_live`, so a failed or skipped final push never blocks it.
- After `submit_match_result` no more pushes are accepted: `result_pending` while the proposal waits for the league
  owner, `result_rejected` after a rejection (3.4). `match_finished` after an approval.

### 3.4 `submit_match_result`

- Caller must be a CONFIRMED referee. The call stores a result **proposal**, not a result: success returns
  `{"status":"pending_approval"}` (jsonb). The match stays unfinished (`SCHEDULED`, `started_at` set) and the standings do not change.
- `p_home_score` and `p_away_score` are the set counts (the same numbers as in `set_scores`).
- `p_set_scores` is the existing GameGrid format: `{"sets": [{"home": h, "away": a}, ...]}`, n to 2n-1 sets, winner with n sets (n = `sets_to_win`, 3 by default: 3 to 5 sets),
  per-set rules (25 points, `deciding_set_points` (15 by default) in the deciding set, 2-point margin; section 3.9). The rules are checked by `check_set_scores`
  before anything is stored. The same function runs in the trigger on `matches`, so the messages are identical, for example
  `winner must have 3 sets and loser must have 0-2 sets` or `set_scores must match final home_score (...) and away_score (...)`.
- Order of checks (as in the SQL): the caller must be a confirmed referee (`not_match_referee`); `match_finished`; `match_not_started`;
  the null check (`invalid_result`); the proposal state (`result_pending` while a proposal is pending, `result_rejected` after a
  rejection, where the referee may not resubmit, and `match_finished` after an approval); then `check_set_scores` (the set rules).
  Only when all checks pass is the proposal stored.
- The set-rule messages are raised as plain `P0001` and reach the client unchanged. Some carry numbers (`set winner must
  score at least 25 points in set 2`, `set must be won by at least 2 points in set 3`), so they cannot be matched by
  equality. On submit, any `P0001` whose message is not one of the identifiers of the table in section 3 means "the
  result breaks the rules": show the message and let the referee correct the sets. A set value that is not a number
  fails earlier with a cast error (`22P02`); that is a bug in the app.
- The proposal waits for the GameGrid league owner or admin. Each owner and admin gets one mail (S104 outbox).
  The live row is kept and frozen by the proposal (there is no separate `final` flag); pushes are refused as in 3.3.
- Decision (GameGrid, owner or admin only):
  - `approve_match_result(p_match_id uuid)` (void): the match becomes FINISHED with the proposal's scores, standings and
    the result log are updated (the log row has source `referee_proposal` and names the referee), and `match_live` is deleted.
  - `reject_match_result(p_match_id uuid, p_reason text)` (void): the reason is optional and up to 500 characters
    (`invalid_reject_reason` above that). `match_live` is deleted and `started_at` stays. The match is not FINISHED and no
    longer live; the owner enters the result directly in GameGrid. The referee cannot resubmit.
- Errors of the decision RPCs: `not_league_admin` (42501) for anyone who is neither owner nor admin; `result_not_pending`
  when there is no pending proposal (for example a second approval).

### 3.5 `set_match_stats_status`

- `p_status` is `recording` or `available`. Only those two (`invalid_stats_status` otherwise). (`none` is set by `abort_live_match`.)
- Callers: the confirmed referee of the match, or a statistician of its home or away team (S108). Anyone else gets
  `not_match_participant` (42501). This replaces `not_match_referee` for this RPC (S110).
- Window: open while the match is started and not FINISHED (also while a proposal is pending or after a rejection).
  After FINISHED it stays open for 24 hours after the submission of the approved proposal, or after the finish when the
  result was entered without a proposal. Otherwise `stats_status_window_closed`.
- GameGrid stores only this flag and the statistics envelope of 3.8. It does not read statistics content.
- Returns nothing (`void`).

### 3.6 Assignments and the referee role

Assignment states (`match_referees.status`):

| Status | Meaning | Start, push, submit and flag statistics |
|---|---|---|
| `pending` | the owner assigned the user; waiting for the answer | no (the match is readable) |
| `confirmed` | accepted, or the user claimed the match with the QR token | yes |
| `declined` | the referee declined or withdrew, or the referee role was withdrawn | no |
| `expired` | not answered before the scheduled time (cron, GameGrid side) | no |
| `revoked` | the owner unassigned the referee | no |

At most one `pending` or `confirmed` row per match. The owner assigns and unassigns in GameGrid (`assign_match_referee`,
`unassign_match_referee`, owner or admin); `assign_match_referee` refuses a match whose scheduled start has passed
(`match_already_started`) and a user without the referee role (`not_a_referee`). Both return the assignment row.

- `respond_match_referee(p_match_id uuid, p_accept boolean)` (assigned user only): `true` confirms a pending assignment;
  `false` declines it, or withdraws a confirmed one before the match starts. Returns the assignment row (jsonb).
  Errors: `not_authenticated` (42501); `invalid_argument` (null); `not_match_referee` (42501, no assignment row for the
  caller on this match); `match_already_started` (after the start, also for a withdrawal); `assignment_not_pending`
  (accept when not pending or when the match is FINISHED or its scheduled start has passed; decline when already declined,
  expired or revoked). A decline or withdrawal notifies the owner (GameGrid side).
- `set_referee_capability(p_on boolean)` (any signed-in user): `false` withdraws the caller's referee role and declines
  the caller's pending and confirmed assignments of matches that have not started. Returns nothing (`void`). `true` is
  refused with `role_granted_by_admin` (P0001) and changes nothing: since S137 (decision 0023) only the GameGrid platform
  owner grants the referee role, in the database (`admin_set_account_role`, not callable by the app). Errors:
  `not_authenticated` (42501), `invalid_argument` (null), `role_granted_by_admin` (`true`).
- `my_assigned_matches()` (any signed-in user; VolleyRef uses this one): the caller's pending and confirmed assignments of
  matches that are not FINISHED, ordered by `scheduled_at`, private leagues included. Columns: `match_id uuid`,
  `league_id uuid`, `league_name text`, `home_team text`, `away_team text`, `scheduled_at timestamptz`, `status text`
  (match status), `referee_status text` (`pending` or `confirmed`), `rules jsonb` (the effective match rules, section 3.9). Error: `not_authenticated` (42501).
- `my_referee_assignments()` (S106): the same filter with the columns `match_id`, `league_name`, `season_name`,
  `home_team_name`, `away_team_name`, `scheduled_at`, `status` (the assignment status). Listed for completeness; the
  referee app uses `my_assigned_matches`.

Both list functions are `security definer` because RLS hides a private league from a referee who is not a member.

### 3.7 Access (`my_match_access`)

- `my_match_access(p_match_id uuid)` returns jsonb:
  `{"can_referee": boolean, "can_record_stats": boolean, "referee_status": "pending" | "confirmed" | null, "can_view_stats_team_ids": [uuid, ...]}`.
  - `can_referee`: the caller is a CONFIRMED referee of the match.
  - `can_record_stats`: the caller is a statistician of the home or away team (S108).
  - `can_view_stats_team_ids`: the team ids (home and/or away) whose statistics the caller may read: statistician, team
    manager (owner or manager role) or grantee of that entry.
  - Strangers and unknown matches get `false`, `null` and `[]`. Error: `not_authenticated` (42501).
- VolleyRef tabs: "Match" and "Statistics" open only when `my_match_access` returns `can_referee` or `can_record_stats`.
  Live and result writes need `can_referee`; statistics writes need `can_record_stats` (`submit_match_statistics`). Reads of
  statistics need the team id in `can_view_stats_team_ids` (3.8).

- A user with read access only (`can_view_stats_team_ids` not empty, `can_referee` and `can_record_stats` both false)
  gets no tab under this rule. How VolleyRef shows read-only statistics is its own choice, pending an owner decision.

### 3.8 Statistics (`submit_match_statistics`, `get_match_statistics`, `my_statistician_matches`)

Statistics content is stored by GameGrid as an envelope; the content format belongs to VolleyRef.

- Envelope: `format_version` (smallint 1..100), `rev` (integer 0..1000000) and `payload` (a JSON object whose stored size,
  `pg_column_size`, is at most 262144 bytes, 256 KB). One stored document per match and team. GameGrid does not parse the payload.
- `submit_match_statistics(p_match_id uuid, p_team_id uuid, p_format_version smallint, p_rev integer, p_payload jsonb)`:
  caller must be a statistician of `p_team_id` (S108). Stored only when `p_rev` is GREATER than the stored `rev`; a stale
  or equal `rev` changes nothing and the stored row comes back, so a retry is safe. Returns
  `{"format_version", "rev", "payload", "updated_at"}`. Allowed from the start of the match while the window of 3.5 is open.
  Errors: `not_authenticated` (42501); `not_match_statistician` (42501, the caller is not a statistician of that team, or no such
  match); `match_not_started`; `stats_window_closed`; `invalid_statistics_payload` (`p_team_id` is not the home or away team,
  `format_version` or `rev` out of range, `payload` null, not an object, or over 256 KB).
- `get_match_statistics(p_match_id uuid, p_team_id uuid)`: returns `{"format_version", "rev", "payload", "updated_at"}`, or
  `null` when nothing was submitted for that entry. Readable by the team's statisticians, the team's managers (owner and
  manager roles, implicit) and users the team has granted access to (team-wide or this match; grants are a GameGrid
  function, S110 and S112). Referees and league owners get nothing unless they are one of those. Errors: `not_authenticated`
  (42501); `not_authorised_for_statistics` (42501).
- `my_statistician_matches()`: one row per entry of a team the caller is a statistician of, for unfinished matches. Columns:
  `match_id uuid`, `league_name text`, `home_team text`, `away_team text`, `scheduled_at timestamptz`, `status text`,
  `my_team_id uuid`. Error: `not_authenticated` (42501).

### 3.9 Match rules (S158, `format_version` 1)

GameGrid stores the rules of a match as one JSON object and sends it as plain JSON (no encoding, no signature; nothing goes
into the QR). The effective rules are the snapshot frozen by `start_match`, else the override of the tournament stage, else the
league rules, with the defaults filled in. They arrive in the claim header (3.1, also the repeat claim), in each
`my_assigned_matches` row (`rules`) and from `get_match_rules(p_match_id)`. The referee cannot change them in VolleyRef.

| Key | Allowed in v1 | Default | Checked by GameGrid |
|---|---|---|---|
| `format_version` | 1 | 1 | yes |
| `sets_to_win` | 2, 3 | 3 | yes (results, live ranges: `current_set` 1..2n-1, sets 0..n) |
| `set_points` | 25 | 25 | yes |
| `deciding_set_points` | 15 | 15 | yes |
| `min_lead` | 2 | 2 | yes |
| `timeouts_per_set` | 2 | 2 | no (VolleyRef only) |
| `timeout_seconds` | 30, 60 | 30 | no |
| `substitutions_per_set` | 6, 8 | 8 | no (soft limit in VolleyRef) |
| `technical_timeouts` | false | false | no |

Client rule (tolerant reader): an unknown key is ignored; an absent key takes the default; `rules` null, absent or not an
object means the defaults. A known key with a wrong JSON type or `null` (`"sets_to_win": "2"`), a fraction (`2.5`), a value
outside the table, or a higher MAJOR `format_version` makes the app refuse to start the match ("update the app"); it never
reads such a value as the default. An integral JSON number is read as that integer (`2.0` is `2`). GameGrid writes known keys
as integers or booleans only. A new key needs no change in the other app until it starts reading it; a key that changes
scoring and must be safe to ignore for old apps needs a new MAJOR `format_version`. Substitutions and timeouts are never sent
to or checked by GameGrid. Shared vectors: `test/contract/match_rules_v1_vectors.json`.

Server effects: `start_match` freezes the rules on the match; the league (or stage) rules can no longer change once a match in
that scope has started or finished (`match_rules_locked`, 42501, GameGrid side); `submit_match_result` and the owner's result
entry are checked against the frozen rules, a final score without sets included (the winner has `sets_to_win` sets, the loser fewer; messages of `check_set_scores` now name the numbers: `total sets must be between 2 and 3`,
`winner must have 2 sets and loser must have 0-1 sets`); `push_match_live` limits `current_set` to 1..2n-1 and the set
counts to 0..n for `sets_to_win` n (n = 3 as before by default). Best of 3 points: 2:0 gives 3, 2:1 gives 2 and 1.

## 4. The live row (`match_live`)

Returned by `start_match` and `push_match_live`, and readable by everybody who can see the match:

```json
{
  "match_id": "uuid",
  "rev": 3,
  "home_is_team_a": true,
  "current_set": 2,
  "home_points": 14,
  "away_points": 12,
  "home_sets": 1,
  "away_sets": 0,
  "completed_sets": [{"home": 25, "away": 20}],
  "serving": "home",
  "updated_at": "timestamptz",
  "updated_by": "uuid"
}
```

Reads: `match_live` is selectable by anon and authenticated when the league is visible, and by a referee with an active
assignment (pending or confirmed) even in a private league. Clients have no insert, update or delete on it.
After an app restart the referee reads the row (a select on `match_live` with the match id) and continues with a
`rev` above the stored one. When the read returns nothing in a started match, the row is gone: the owner aborted the
match (`abort_live_match` also deletes the assignment, so the next `push_match_live` or `start_match` raises
`not_match_referee`), or a decision was made on the proposal (a push then raises `match_finished` after an approval and
`result_rejected` after a rejection). Do not call `start_match` to recreate the row. The row is kept while a result proposal is pending, and deleted by the owner's approval or by rejection (section 3.4).

## 5. Home and away

- GameGrid `home_*` and `away_*` are fixed. VolleyRef may swap its sides (`swapCount`) or tie-break swap them.
  `push_match_live` always carries the values of the CURRENT mapping computed by the app, so a swap never corrupts
  the stored home and away.
- `home_is_team_a` is set once, by `start_match`. It is not changed by pushes.
- Team names typed in VolleyRef never overwrite GameGrid names.

## 6. Status and lock

Display status of a match (derived, the `match_status` enum is not changed):

| Display | Condition |
|---|---|
| scheduled | `status = 'SCHEDULED'` and `started_at` is null |
| live | `status = 'SCHEDULED'` and `started_at` is not null (`match_live` row exists) |
| finished | `status = 'FINISHED'` |

A match whose proposal was rejected matches the `live` condition above without a `match_live` row. Use the lock
rule below, not the display table, to decide whether writes are allowed. GameGrid's display still shows such a match as live
(follow-up recorded in the S111 Backtrack).

Lock (trigger `guard_live_match` on `matches`):

- While a match is live, a client write (not via an RPC) to `status`, `home_score`, `away_score` or `set_scores`
  raises `match_is_live`. The owner's direct edits are blocked too; the owner can use `abort_live_match`.
- A match with a pending result proposal is still live: the lock holds until the owner decides it with `approve_match_result`
  or `reject_match_result` (section 3.4). After either decision the client lock ends (`guard_live_match` treats a match with an
  approved or rejected proposal as not live).
- After a rejection the match is `SCHEDULED` with `started_at` set, no `match_live` row, and it is not live for the lock.
  The owner may enter the result directly in GameGrid.
- `started_at`, `started_by` and `stats_status` can be written only by the RPCs, at any time. A client write raises
  `match_state_rpc_only`.
- A started match that is FINISHED cannot be reopened by a client (`match_is_live`). The owner may still correct a
  FINISHED result and keep it FINISHED (decision 0002), logged in `match_result_log` as `overwritten`.
- A client cannot bypass the lock with its own `set_config('app.referee_rpc', 'on')`: the bypass needs a
  non-client database role.

## 7. Errors in the referee app

| Message | Meaning | Suggested handling |
|---|---|---|
| `invalid_or_expired_claim` (returned) | wrong, expired, revoked or used token | show "code not valid, ask the owner for a new code" |
| `referee_role_required` (returned) | the user has no referee role | ask the user to contact the GameGrid administrator, who grants the role; then claim again. Do not say the code is still valid: the role is checked before the token, so the code may be invalid or expire meanwhile. Do not offer a self-declaration |
| `role_granted_by_admin` (raised, P0001) | `set_referee_capability(true)` was called | the role is granted by the administrator, not declared: show "ask the administrator" and do not retry |
| `claim_rate_limited` | too many failed claims | wait 10 minutes; no retry loop |
| `match_already_has_referee` | another referee is assigned | ask the owner to revoke, or stop |
| `match_already_started` / `match_not_started` | state does not fit the call | after an app restart, read the live row and continue with `push_match_live` (a higher `rev`); do not start again |
| `match_finished` | no more writes | stop pushing; the final result is already stored |
| `not_match_referee` | no confirmed assignment for the caller (removed, declined or still pending) | stop writing; show "assignment removed or not accepted" and read `my_assigned_matches` |
| `assignment_not_pending` | the answer does not fit the status (accept after accepting, decline after expiry) | read `my_assigned_matches` and show the current status |
| `result_pending` | the result waits for the league owner | stop pushing and submitting; show "result sent, waiting for the league owner" |
| `result_rejected` | the owner rejected the result | stop; the owner enters the result in GameGrid; no resubmission |
| `invalid_live_payload` | a value is out of range or the wrong shape | a bug in the app; do not retry the same payload |
| `invalid_result`, `invalid_stats_status`, `invalid_argument`, `invalid_statistics_payload` | bad argument | a bug in the app |
| `not_match_participant`, `not_match_statistician`, `not_authorised_for_statistics` | the user has no right for this match or team | hide the tab (see `my_match_access`) or show "no access" |
| `stats_status_window_closed`, `stats_window_closed` | outside the statistics window | show "statistics can no longer be sent or flagged" |
| `match_not_started` (statistics RPCs) | the match has not started | show the state and stop |
| set-rule messages of `check_set_scores` (3.4) | the result breaks the volleyball rules | show the message, let the referee correct the sets |

Server-side error texts are stable identifiers (the list above). Map on the `message` field, not on the code or the HTTP
status (section 2): `42501` is shared by several identifiers, and an expired session is `PGRST301`, handled by one
refresh and retry. Unknown `42501`: not signed in. Unknown `P0001` on `submit_match_result`: a set-rule message (3.4).

Hints for the cases that look alike:

- `result_pending` after a submit that timed out: the first call may have been stored. Do not submit again; show "result sent, waiting for the league owner".
- `match_finished` on a push after the final submit is not an error to show: the owner approved, the match is closed.
- The claim can fail without raising: check the `error` key first, then the header `status` (3.1).

## 8. Versioning

- Inside `v=2`, changes are additive only: new optional fields and new RPCs. Existing argument names, meanings,
  ranges and error messages do not change.
- The GameGrid v0.10.0 match rules (S158, section 3.9) stay inside `v=2`: for the default rules (best of 5) the
  `push_match_live` ranges and the `check_set_scores` message texts are unchanged; for a match with `sets_to_win` 2 the
  numbers follow the frozen rules. `test/contract/referee_rpc_errors_vectors.json` now holds message templates with `%`.
- The GameGrid v0.9.0 changes (section 10) change the behaviour of four existing RPCs for callers that are not confirmed
  referees, and `submit_match_result` returns a value instead of `void`. They are NOT a new payload version: the QR v2 format is unchanged.
- A breaking change is a new payload version (`v=3`). GameGrid then shows both forms for at least one VolleyRef release,
  and the app keeps reading `v=2` for at least one VolleyRef release after that.
- The shared test vectors (section 1) change only with a new `v`.

## 9. Not in this contract

- Teams and players roster (follow-up idea in S86).
- The content format of statistics (VolleyRef owns it; section 3.8 fixes only the envelope and the access rules) and the Firebase share of VolleyRef (Q-S86-7, Q-S86-8).
- Realtime on the public page (GameGrid polls `match_live` every 10 seconds, Q-S86-9).
- The GameGrid UI for referee management (S63, S64); the RPCs behind it are in section 3.
- Result correction after finish beyond the owner rule above (S69).

## 10. Changelog

- **GameGrid v0.10.0, tournament knockout matches** (S151, 2026-12-30; no change of the contract): in a tournament or a league playoff a match row is created later, when both teams of its bracket node are known (the winner of the feeding match). Every match row still has two known teams, so claim, start, push and submit work as before; a referee assignment is made by the owner as for any match. When the owner corrects a result before the next match started, the team in that SCHEDULED match is replaced in place (same match id, QR and assignment stay valid); the referee sees the new team name.

- **GameGrid v0.10.0, match rules** (S158, 2026-12-29; additive inside v2, QR unchanged; agreed with the VolleyRef session):
  - `rules` (match rules object, `format_version` 1, section 3.9) in the `claim_match_referee` header (also the repeat claim) and in
    each `my_assigned_matches` row; new RPC `get_match_rules(p_match_id)` for the confirmed referee, the owner and admins
    (`not_match_referee` otherwise).
  - Matches can be played to two won sets (`sets_to_win` 2); `push_match_live` and `submit_match_result` follow the frozen rules.
    The `check_set_scores` messages `total sets must be between 3 and 5` and `winner must have 3 sets and loser must have 0-2 sets`
    carry the numbers of the rules (identical text in best of 5).
  - Client rule: unknown key ignored, absent key takes the default, an unsupported value of a known key or a higher MAJOR
    `format_version` means refuse to start ("update the app").
  - New migration `20261231100100_match_rules.sql`; vectors `test/contract/match_rules_v1_vectors.json`.

- **GameGrid v0.9.1, account roles** (S137, decision 0023; the change ships with the v0.9.1 release of GameGrid):
  - `set_referee_capability(true)` raises `role_granted_by_admin` (P0001) and writes nothing; `false` works as before.
  - `referee_role_required` now means "ask the administrator": the referee role is granted by the platform owner, not by the user.
  - New migrations `20261228100000_account_role_values.sql` and `20261228100100_account_roles.sql`.

Version names are GameGrid release labels (`v0.X.0`, see the roadmap). The referee app has its own versions.

- **GameGrid v0.9.0, Referee integration** (contract change S111, 2026-12-23; the change ships with the v0.9.0 release of GameGrid):
  - Referee role: `set_referee_capability(p_on)`, declared by the user on their own profile. `claim_match_referee` returns
    `{"error":"referee_role_required"}` without the role (no attempt counted, the token is not used up but not checked either). A claim never grants the role.
  - Assignments: the owner assigns a referee in GameGrid as `pending`; the referee accepts or declines with
    `respond_match_referee`. A QR claim makes the claimer `confirmed` at once. `my_assigned_matches()` lists pending and confirmed assignments.
  - Only confirmed referees may `start_match`, `push_match_live`, `submit_match_result` and flag statistics. A pending referee gets `not_match_referee`.
  - Results: `submit_match_result` stores a proposal and returns `{"status":"pending_approval"}` (it returned `void` before).
    The match stays unfinished until the league owner or an admin approves (`approve_match_result`) or rejects
    (`reject_match_result`). New error texts `result_pending` and `result_rejected`.
  - Access and statistics: `my_match_access`, `submit_match_statistics`, `get_match_statistics`, `my_statistician_matches`.
    `set_match_stats_status` also accepts statisticians and refuses others with `not_match_participant`.
  - Unchanged: the QR v2 format and `test/contract/referee_link_v2_vectors.json`, the payload version `v=2`, and the argument
    names of the S86 rows.
- **S66 (docs, 2026-12-23):** added the Identity paragraph under the header (Supabase Auth only; decisions 0010 and 0020; link to the referee-app thread in the roadmap). No change to the RPCs or the QR format.
- **docs, 2026-12-23:** client guidance from the VolleyRef claim spec review (error mapping by `message`, expired session, push and submit details, restart recovery, claim on a finished match). No SQL change.
