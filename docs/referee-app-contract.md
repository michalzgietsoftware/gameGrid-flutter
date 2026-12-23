# GameGrid to VolleyRef contract

**For:** the VolleyRef referee app (`refereeApp` repository). **Owner spec:** S86 (`specification/2026-12-08_0950-referee-app-link-contract.md`).
**Source of truth:** the migrations `supabase/migrations/20261208140000_referee_link_schema.sql` to `20261208150200_referee_link_fixes2.sql`.
If this page and the SQL disagree, the SQL wins; open an issue in GameGrid.

Both apps use ONE Supabase project and its Auth users. The referee app calls the RPCs below directly with the
publishable (anon) key and the signed-in user's JWT. There is no Edge Function, no service-role key and no
GameGrid server code in between. The referee app must never contain a service-role key.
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

- Every function is `security definer` with `search_path = public`. The execute privilege is granted to
  `authenticated` only. The function checks `auth.uid()` first and re-checks assignment or ownership on the match row
  on every call. A revoked or aborted assignment stops all writes at once.
- Errors: a raised error carries its text in `message` (the table lists the texts). The HTTP status depends on
  PostgREST (a raised `P0001` is typically 400, `42501` typically 403); match on `message`, not on the status.
  A call without a session (anon role) has no execute privilege and fails with "permission denied" (`42501`); do not rely on the text.
  `not_authenticated` is raised only when the role is `authenticated` but `auth.uid()` is null (not expected in practice).
- JSON arguments: a `p_live` object with integer fields only (see `push_match_live`). Integers with a decimal part
  (`25.0`) or a sign are rejected.

## 3. RPCs

Each row lists the callers, the success result and every error message a caller can see. Errors marked *raised*
use SQLSTATE `P0001` unless shown as `42501`.

| RPC and arguments | Caller | Success result | Errors |
|---|---|---|---|
| `claim_match_referee(p_match_id uuid, p_token text)` | any signed-in user | match header (below), or `{"error":"invalid_or_expired_claim"}` | `not_authenticated` (42501); `claim_rate_limited`; `match_finished`; `match_already_has_referee` |
| `start_match(p_match_id uuid, p_home_is_team_a boolean)` | assigned referee | live row (below), `rev` 0 | `not_authenticated` (42501); `not_match_referee` (42501); `match_finished`; `match_already_started`; `invalid_live_payload` (`p_home_is_team_a` null) |
| `push_match_live(p_match_id uuid, p_rev integer, p_live jsonb)` | assigned referee | the stored live row | `not_authenticated`; `not_match_referee` (42501); `match_finished`; `match_not_started`; `invalid_live_payload` |
| `submit_match_result(p_match_id uuid, p_home_score smallint, p_away_score smallint, p_set_scores jsonb)` | assigned referee | nothing (`void`) | `not_authenticated`; `not_match_referee` (42501); `match_finished`; `match_not_started`; `invalid_result`; the set-rule messages of `validate_set_scores` (below) |
| `set_match_stats_status(p_match_id uuid, p_status text)` | assigned referee | nothing (`void`) | `not_authenticated`; `not_match_referee` (42501); `invalid_stats_status`; `stats_status_window_closed` |
| `create_referee_invite(p_match_id uuid)` | league owner | `{"token": "<22 chars>", "expires_at": "<timestamptz>"}` (token returned once) | `not_authenticated`; `not_league_owner` (42501); `match_finished`; `match_already_started` |
| `abort_live_match(p_match_id uuid)` | league owner | nothing (`void`) | `not_authenticated`; `not_league_owner` (42501); `match_finished`; `match_not_started` |

Owner RPCs (`create_referee_invite`, `abort_live_match`) are for GameGrid only. The referee app calls the first
five rows.

### 3.1 `claim_match_referee`

- Success: `{"match_id", "league_id", "league_name", "scheduled_at", "home": {"id", "name"}, "away": {"id", "name"}, "status"}`.
  `status` is `SCHEDULED` or `FINISHED`.
- Invalid token (wrong, unknown, expired, revoked, already claimed by someone else, or the match does not exist):
  the call **returns** `{"error":"invalid_or_expired_claim"}`. It does NOT raise, so the failed attempt is recorded.
  **Check the `error` key on every claim.** The same value covers every cause, on purpose.
- Same user claiming again while still assigned: returns the header again (idempotent).
- Rate limit: 5 failed attempts by one user on one match within 10 minutes. The 6th call raises `claim_rate_limited`
  before the token is checked. Parallel bursts can slightly exceed 5 (known, accepted: 128-bit tokens).
- A second referee for the same match raises `match_already_has_referee` (one active referee per match, Q-S86-6).

### 3.2 `start_match`

- Creates the `match_live` row with `rev = 0`, `current_set = 1`, all points and sets 0, `completed_sets = []`,
  `serving = null`, and `home_is_team_a = p_home_is_team_a`. Sets `matches.started_at` and `started_by`.
- Pick `p_home_is_team_a` so that VolleyRef team A equals GameGrid home when true (the referee app labels A = home
  at claim time, see section 5).

### 3.3 `push_match_live`

`p_live` (all keys are required except `serving`; `completed_sets` is an empty array before the first set ends):

| Key | Type and range |
|---|---|
| `current_set` | integer 1..5 |
| `home_points`, `away_points` | integer 0..99 (points of the current set) |
| `home_sets`, `away_sets` | integer 0..3 |
| `serving` | `"home"`, `"away"` or `null` (optional) |
| `completed_sets` | array of `{"home": 0..99, "away": 0..99}` objects with exactly these two keys |

Length rule of `completed_sets` (checked by the server):

- `current_set - 1` entries while play goes on, or
- `current_set` entries when one side has 3 sets (the final state before `submit_match_result`).

Note the different shape from `set_scores` (section 3.4): here it is a plain array.

- `p_rev` is an integer 0..1000000. The row changes only when `p_rev` is GREATER than the stored `rev`. A stale or equal
  `rev` returns the stored row and raises nothing, so a retry after reconnect is safe. Undo is a normal push with a
  higher `rev`.
- Success returns the stored `match_live` row (section 4).

### 3.4 `submit_match_result`

- `p_set_scores` is the existing GameGrid format: `{"sets": [{"home": n, "away": n}, ...]}`, 3 to 5 sets, winner with 3 sets,
  per-set rules (25 points, 15 in a deciding fifth set, 2-point margin). Validated by the existing trigger
  `validate_set_scores` for every writer. Its messages are shown as raised text, for example `winner must have 3 sets
  and loser must have 0-2 sets` or `set_scores must match final home_score (...) and away_score (...)`.
- `p_home_score` and `p_away_score` are the set counts (the same numbers as in `set_scores`).
- Write-once: a second call raises `match_finished`. The call sets `FINISHED`, runs the league status trigger and
  `match_result_log` (with the referee as `changed_by`), and deletes `match_live`.
- Null score or null `p_set_scores` raises `invalid_result`.

### 3.5 `set_match_stats_status`

- `p_status` is `recording` or `available`. Only those two. (`none` is set by `abort_live_match`.)
- Allowed while the match is live, or within 24 hours after its last transition to `FINISHED`.
- GameGrid stores only this flag. It never receives statistics content.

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

Reads: `match_live` is selectable by anon and authenticated when the league is visible, and by the assigned referee
even in a private league. Clients have no insert, update or delete on it.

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

Lock (trigger `guard_live_match` on `matches`):

- While a match is live, a client write (not via an RPC) to `status`, `home_score`, `away_score` or `set_scores`
  raises `match_is_live`. The owner's direct edits are blocked too; the owner can use `abort_live_match`.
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
| `claim_rate_limited` | too many failed claims | wait 10 minutes; no retry loop |
| `match_already_has_referee` | another referee is assigned | ask the owner to revoke, or stop |
| `match_already_started` / `match_not_started` | state does not fit the call | after an app restart, read the live row and continue with `push_match_live` (a higher `rev`); do not start again |
| `match_finished` | no more writes | stop pushing; the final result is already stored |
| `not_match_referee` | assignment removed | stop writing; show "assignment removed" |
| `invalid_live_payload` | a value is out of range or the wrong shape | a bug in the app; do not retry the same payload |
| `invalid_result`, `invalid_stats_status` | bad argument | a bug in the app |
| `stats_status_window_closed` | flag outside the allowed window | show "statistics can no longer be flagged" |
| set-rule messages of `validate_set_scores` | the result breaks the volleyball rules | show the message, let the referee correct the sets |

Server-side error texts are stable identifiers (the list above). Map on the `message` field.

## 8. Versioning

- Inside `v=2`, changes are additive only: new optional fields and new RPCs. Existing argument names, meanings,
  ranges and error messages do not change.
- A breaking change is a new payload version (`v=3`). GameGrid then shows both forms for at least one VolleyRef release,
  and the app keeps reading `v=2` for at least one VolleyRef release after that.
- The shared test vectors (section 1) change only with a new `v`.

## 9. Not in this contract

- Teams and players roster (follow-up idea in S86).
- Statistics content and the Firebase share of VolleyRef (Q-S86-7, Q-S86-8).
- Realtime on the public page (GameGrid polls `match_live` every 10 seconds, Q-S86-9).
- League roles and referee management UI (S63, S64, v0.8.0 and later).
- Result correction after finish beyond the owner rule above (S69).
