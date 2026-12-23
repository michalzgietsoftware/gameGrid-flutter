# S110 VolleyRef match access check and statistics from statisticians

**Status:** Done | **Release:** v0.9.0 Referee integration | **ID:** S110

**Depends on:** `2026-12-09_1410-statistician-role-schema.md`, `2026-12-06_1420-referee-result-submission.md`

## TLDR

Backend (owner requirement C, 2026-12-09). VolleyRef asks GameGrid what the signed-in user may do for a match: `my_match_access(p_match_id)` returns `{can_referee, can_record_stats}`. Only a confirmed assigned referee (S63) or a statistician of one of the two teams (S108) may open the "Match" and "Statistics" tabs; VolleyRef enforces the tabs, GameGrid enforces every write. Statistics values are accepted only from a statistician: `submit_match_statistics` stores one versioned JSON document per match and team in `match_statistics`. `set_match_stats_status` accepts statisticians as well as the referee. `my_statistician_matches()` lists the upcoming matches of the caller's teams for VolleyRef. Owner decision 2026-12-09: the statistics of a match (the resource behind VolleyRef's statistics link/page) are readable ONLY by the team's statisticians, every manager of the team (`team_managers`, roles `owner` and `manager`, implicit access without a grant; owner decision 2026-12-09), and registered users authorised in `team_statistics_grants` by a statistician of the team or the team owner (per team, optionally narrowed to one match); league owners and admins get no automatic access. GameGrid stores only (opaque versioned JSON), no display in v0.9.0 (decided).

## Goal

GameGrid decides who may use a match in VolleyRef and stores statistics only from statisticians.

## Non-goals

- No statistics display in GameGrid (owner decision 2026-12-09; Backlog). GameGrid stores and serves the JSON to authorised readers only.
- No grant UI (S112).
- No definition of the statistics format beyond an envelope (VolleyRef owns the content; S111 records the envelope in the contract).
- No public statistics.

## Legacy behaviour reference

NEW. S86 `set_match_stats_status` (flag only, "GameGrid never receives statistics content": changed here).

## Design notes

```
match_statistics(
  match_id uuid references matches(id) on delete cascade,
  team_id uuid references teams(id) on delete cascade,          -- league entry, home or away
  format_version smallint not null check (format_version between 1 and 100),
  payload jsonb not null check (pg_column_size(payload) <= 262144),
  rev integer not null check (rev between 0 and 1000000),
  submitted_by uuid not null references auth.users(id),
  updated_at timestamptz not null default now(),
  primary key (match_id, team_id)
)
```

| RPC | Caller | Effect | Errors |
|---|---|---|---|
| `my_match_access(p_match_id uuid)` returns `{"can_referee": bool, "can_record_stats": bool, "referee_status": "pending"/"confirmed"/null, "can_view_stats_team_ids": [uuid]}` | authenticated | read only; `can_referee` = confirmed referee; `can_record_stats` = `is_match_statistician`; `can_view_stats_team_ids` = the home/away entries whose statistics the caller may read (`can_view_team_statistics`) | none (all false/empty for strangers) |
| `get_match_statistics(p_match_id uuid, p_team_id uuid)` returns `{format_version, rev, payload, updated_at}` or null | authenticated with `can_view_team_statistics` | read only | `not_authorised_for_statistics` (42501) |
| `submit_match_statistics(p_match_id uuid, p_team_id uuid, p_format_version smallint, p_rev integer, p_payload jsonb)` | statistician of `p_team_id`'s linked profile | upsert when `p_rev` > stored `rev` (stale rev returns the stored row, like `push_match_live`); allowed from `started_at` until 24 h after the proposal or FINISHED | `not_match_statistician` (42501), `match_not_started`, `stats_window_closed`, `invalid_statistics_payload` (not an object, too large, wrong team) |
| `set_match_stats_status` (S86, new body) | confirmed referee OR statistician of either team | as before | as before, plus `not_match_statistician` text replaced by `not_match_participant` |
| `my_statistician_matches()` | authenticated | `(match_id, league_name, home_team, away_team, scheduled_at, status, my_team_id)` for not finished matches of teams the caller is a statistician of | none |

- RLS on `match_statistics`: select only where `can_view_team_statistics(match_id, team_id)`; no direct writes. League owners/admins, referees and members of other teams have no automatic access; all managers of the team have (owner decision 2026-12-09).
- Access grants (owner decision 2026-12-09):

```
team_statistics_grants(
  id uuid pk default gen_random_uuid(),
  team_profile_id uuid not null references team_profiles(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,     -- registered users only
  match_id uuid null references matches(id) on delete cascade,           -- null = every match of the team
  granted_by uuid not null references auth.users(id),
  granted_at timestamptz not null default now()
)
unique (team_profile_id, user_id, coalesce(match_id, '00000000-0000-0000-0000-000000000000'))
```

  - `can_view_team_statistics(p_match_id, p_team_id)` (`stable`, `security definer`): let `tp` = `teams.team_profile_id` of `p_team_id` (null means nobody); true when the caller is a statistician of `tp` (S108), any manager of `tp` (`is_team_manager(tp)`, roles `owner` or `manager`), or has a grant on `tp` with `match_id` null or `= p_match_id`; and `p_team_id` is the home or away entry of `p_match_id`.
  - Managers never need a grant; granting to a current manager or statistician of the team returns `already_has_access` (no row). A grant row stays if the grantee later becomes a manager (harmless, revocable).
  - `grant_statistics_access(p_team_profile_id uuid, p_email text, p_match_id uuid default null)`: caller is a statistician of that team or its owner; the grantee is found by exact email in `auth.users` (confirmed accounts only); an unknown email returns `user_not_found` (no invitation in v0.9.0, and the RPC does not reveal anything else about the account); a match id must belong to a league entry linked to the team. Returns the grant row with the grantee's display name.
  - `revoke_statistics_access(p_grant_id uuid)`: the same callers (any statistician of the team or the owner, not only the granter), or the grantee removing themselves.
  - `list_statistics_access(p_team_profile_id uuid)`: any manager or statistician of the team; returns the grants and the implicit readers (managers and statisticians, marked `via_role`) with display names (never emails).
  - RLS on `team_statistics_grants`: RLS on, no client privilege (RPC only).
  - When a statistician loses the role (S108), the grants they made stay (they belong to the team); the owner can revoke them.
- A referee who is not a statistician cannot send statistics (owner rule); a statistician who is not the referee cannot start, push or submit results.
- Personal data: statistics refer to players by jersey number (S90 section 8); not public; deleted with the match. The grant list holds user ids of authorised readers (personal data of those users; deleted with their account or the team).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_match_statistics.sql` | create | table, RLS, RPCs, new body of `set_match_stats_status` |
| `supabase/tests/match_statistics.test.sql` | create | pgTAP |
| `supabase/tests/referee_link_rpcs.test.sql` | change | stats status callers |
| `supabase/CLAUDE.md` | change | file map |

## Service API

None (VolleyRef calls the RPCs; GameGrid display is Backlog).

## Controller API

None.

## l10n keys

None.

## Acceptance criteria

- [x] `my_match_access` returns the right pair for: confirmed referee, pending referee (`false`, status `pending`), statistician of home, of away, of an unrelated team, owner, stranger.
- [x] `submit_match_statistics` is refused for referees who are not statisticians, for statisticians of the other team, before the start and after the window; a stale `rev` changes nothing.
- [x] Payload over 256 KB or not an object is refused.
- [x] Removing the statistician role (S108) blocks the next submission at once.
- [x] Anon cannot execute any of the RPCs.
- [x] Statistics read matrix (pgTAP): statistician of the team, team owner, team manager (role `manager`), team-wide grantee and match grantee can read; a match grantee cannot read another match; a manager or statistician of the other team, the league owner/admin, the referee and a stranger (not a member of the team) cannot; a manager removed from `team_managers` loses access at once; revoking a grant or deleting the grantee's account removes access at once.
- [x] Only a statistician of the team or its owner can grant or revoke (a plain manager reads but cannot grant); a grantee can remove their own grant; unknown or unconfirmed emails return `user_not_found`; a match not involving the team is refused.
- [x] `my_match_access.can_view_stats_team_ids` matches `can_view_team_statistics` for every case above.

## Tests to write

- `supabase/tests/match_statistics.test.sql`

## Open questions

- Statistics envelope and content format belong to VolleyRef; until its thread defines them, `format_version = 1` means "opaque JSON object". Store only, no display: decided 2026-12-09.

## Done when

- [x] Acceptance criteria above all checked
- [x] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [x] No new user-facing strings
- [x] `supabase/CLAUDE.md` updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Implementation in `supabase/migrations/20261222190000_match_statistics.sql` (iteration 1) deviates from the design notes as follows.

1. `set_match_stats_status` refused a non-participant with `not_match_referee` (S63/S65 text), not `not_match_statistician` as the table says. The new refusal is `not_match_participant` (42501). Assertions updated in `supabase/tests/referee_link_rpcs.test.sql` (stranger and referee of match E) and `supabase/tests/referee_assignment_states.test.sql` (pending referee).
2. `set_match_stats_status` keeps `set search_path = public`: the S86 catalogue test in `referee_link_rpcs.test.sql` pins it for the seven referee RPCs. The body uses fully qualified names. The new functions use `search_path = ''`.
3. The window logic moved into the internal helper `match_stats_window_open(matches)`, shared by `set_match_stats_status` and `submit_match_statistics`. A FINISHED match with neither a pending or approved proposal nor a FINISHED log now closes the window. The S65 code let a NULL window start pass the refusal (`if not (... null)` does not raise), so this is a tightening.
4. `match_statistics.submitted_by` and `team_statistics_grants.granted_by` are nullable with `on delete set null`, not `not null`. A `not null` foreign key without an action would block deleting the account of the statistician or the owner who made the row or grant. Same reasoning as `match_result_proposals.submitted_by` (S65).
5. `team_statistics_grants` uniqueness is a unique index on `(team_profile_id, user_id, coalesce(match_id, '00000000-...'))`. A table constraint with an expression is not valid SQL.
6. The grant refusals `user_not_found` and `already_has_access` are returned as `{"error": ...}` (jsonb), not raised, following the S108 claim and S122 probe pattern. The spec only says "returns".
7. Grantee lookup also excludes banned accounts (`banned_until`), as the S122 e-mail rule does. The spec only required confirmed accounts.
8. Payload size is checked in the RPC with `pg_column_size(p_payload)`, the same measure as the table check, so the refusal and the constraint agree.
9. Additional internal helper `is_team_statistician(team_profile_id, user)` (team-scoped statistician test, S108 rules). The spec names only `can_view_team_statistics`. No API execute.
10. `get_match_statistics` and `submit_match_statistics` return jsonb (`{format_version, rev, payload, updated_at}`), and `null` when no row exists for `get_match_statistics`.
- Verifier minors (accepted, follow-up candidates): `grant_statistics_access` has no rate limit, so a team statistician or owner can probe which confirmed e-mail addresses have accounts (a hit returns a grant, a miss `user_not_found`; `match_not_for_team` is checked after the e-mail lookup). Deferred: a follow-up can reuse the S122 limiter and check the match first. `list_statistics_access` lists a user twice when they hold both a grant and a manager or statistician role (the rows differ by `grant_id` / `via_role`).
