# S150 Tournament schema and RLS

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S150

**Depends on:** `2026-12-06_1335-rls-policies-rewrite.md`, `2026-12-16_1000-league-start-conditions.md`, `2026-12-29_1100-tournaments-design-record.md`

## TLDR

One additive migration: the `competition_format` enum and `leagues.format`, the tables `league_stages`, `league_groups`, `league_group_teams` and `bracket_nodes`, nullable `stage_id`, `group_id` and `court` on `matches`, consistency triggers, and RLS that lets anyone who can see the league read the new rows while no client can write them directly. Existing leagues become `format = 'league'` and behave exactly as before. pgTAP covers the schema, the consistency triggers and the RLS matrix.

## Goal

The storage of S145 sections 1 and 5, with the security boundary in place before any RPC (S151) or UI exists.

## Non-goals

- No RPCs, no advancement, no lifecycle change (S151).
- No Flutter code (S152).
- No change to any applied migration.

## Legacy behaviour reference

NEW (S145). Pattern: S94 team links (additive columns, RPC-only writes), S56 RLS predicates.

## Behaviour

- `create type competition_format as enum ('league', 'groups_knockout', 'knockout')`; `alter table leagues add column format competition_format not null default 'league'`. A trigger refuses a change of `format` unless the league is PLANNED and has no match (`league_format_locked`, SQLSTATE 42501 like `league_start_date_locked`).
- `create type stage_kind as enum ('groups', 'knockout')`.
- `league_stages`: `id uuid pk`, `league_id uuid not null references leagues on delete cascade`, `kind stage_kind not null`, `position smallint not null check (position in (1, 2))`, `qualifiers_per_group smallint null check (between 1 and 7)`, `best_next_placed smallint null check (between 0 and 15)`, `playoff_qualifiers smallint null check (between 2 and 16)`, `third_place_match boolean not null default true`, `courts smallint not null default 2 check (between 1 and 8)`, `slot_minutes smallint not null default 50 check (between 30 and 180)`, `stage_break_minutes smallint not null default 15 check (between 0 and 120)`, `first_match_at timestamptz null`, `drawn_at timestamptz null`, `drawn_by uuid null references auth.users on delete set null` (current draw, S145 T11/T12; history in `league_draws`), `round_dates date[] null` (playoff), `auto_generate boolean not null default true` (playoff, S145 section 8), `finished_at_before_playoff timestamptz null` (set when a playoff reopens a FINISHED league, so removing it can restore FINISHED), `generated_at timestamptz null`, audit columns; `unique (league_id, position)`, `unique (league_id, kind)`.
- Stage shape trigger: `groups` only in a `groups_knockout` league at position 1; `knockout` at position 2 in `groups_knockout` or `league` (playoff), at position 1 in `knockout`.
- `league_groups`: `id`, `stage_id references league_stages on delete cascade`, `name text not null check (name ~ '^[A-P]$')`, `position smallint not null`; `unique (stage_id, name)`.
- Team freeze: a trigger on `teams` refuses insert and delete (and a change of `league_id`) in a league whose first stage has `drawn_at` (`tournament_teams_frozen`).
- `league_draws` (append-only draw log, S145 Q7): `id`, `stage_id references league_stages on delete cascade`, `number smallint not null` (1, 2, … per stage), `kind text check (kind in ('groups','seeding'))`, `options jsonb not null` (group count, seeded or protected team ids), `result jsonb not null` (groups with team ids and names at draw time, or the seed order), `drawn_at`, `drawn_by`, `reset_at null`, `reset_by null`, `reset_reason text null`; `unique (stage_id, number)`. A trigger refuses every update except setting the three reset columns once, and every delete except the league cascade. Same RLS as the other tables (readable where the league is visible, no client writes).
- `league_group_teams`: `team_id uuid pk references teams on delete cascade`, `group_id uuid not null references league_groups on delete cascade`, `pot smallint null check (pot = 1)`, `manual_rank smallint null check (manual_rank >= 1)`. Trigger: team and group belong to the same league.
- `bracket_nodes`: as S145 section 5; `unique (stage_id, kind, round, position)`, `match_id uuid null unique references matches on delete set null`, source columns `check (… ~ '^(seed:\d+|group:[A-P]:\d|best:\d:\d+|table:\d+|winner:\d:\d+|loser:\d:\d+|bye)$')`, team columns reference `teams`, self references for `next_node_id` and `loser_next_node_id`. Trigger: the stage is of kind `knockout`.
- `matches`: `add column stage_id uuid null references league_stages on delete restrict`, `group_id uuid null references league_groups on delete restrict`, `court smallint null check (court between 1 and 8)`. Trigger `matches_stage_consistency`: stage and group belong to the match's league; `group_id` needs a `groups` stage; both teams are in that group. Index on `(stage_id)`, `(group_id)`.
- RLS: enable on the four new tables. `select` policy = the league of the row is visible (reuse the S56 helper used by `matches_select`, so public leagues are readable by `anon`). No insert, update or delete policy; `revoke insert, update, delete` from `anon` and `authenticated` (S89 pattern), `revoke truncate` (S120 pattern).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_tournament_schema.sql` | create | everything above |
| `supabase/tests/tournament_schema.test.sql` | create | columns, checks, triggers, defaults |
| `supabase/tests/rls_tournament.test.sql` | create | read matrix (owner, admin, viewer, stranger, anon on public and private), write refusals |
| `supabase/tests/rpc_permissions.test.sql` | change | new tables in the grant checks, if that file lists tables |
| `supabase/CLAUDE.md`, `docs/rbac.md` | change | new tables and their policies |

## Service API

None.

## Controller API

None.

## l10n keys

None.

## Acceptance criteria

- [ ] After the migration every existing league has `format = 'league'`; `lifecycle`, `standings`, `schedule_generation`, `referee_link_rpcs` and every other existing pgTAP file pass unchanged.
- [ ] `format` changes only while PLANNED with no match (pgTAP).
- [ ] A stage of the wrong kind or position for the format is refused; a second stage of the same kind is refused.
- [ ] A match with a group of another league, or with a team outside its group, is refused; a match without stage stays valid.
- [ ] `anon` reads stages, groups, group teams and nodes of a public league, not of a private one; a viewer reads them; nobody but the service role writes them directly (pgTAP RLS matrix).
- [ ] After `drawn_at` is set, adding or deleting a team of that league is refused with `tournament_teams_frozen`.
- [ ] Deleting a league cascades through stages, groups, group teams and nodes.

## Tests to write

- `supabase/tests/tournament_schema.test.sql`
- `supabase/tests/rls_tournament.test.sql`

## Open questions

- `round_dates date[]` for playoffs versus one row per round. Default: the array (at most 4 rounds for 16 qualifiers).

## Done when

- [ ] `supabase test db` green; `supabase db reset` applies cleanly
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
