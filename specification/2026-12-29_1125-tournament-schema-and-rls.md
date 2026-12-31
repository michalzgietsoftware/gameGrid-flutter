# S150 Tournament schema and RLS

**Status:** Done | **Release:** v0.10.0 Teams & managers | **ID:** S150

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

- `create type competition_format as enum ('league', 'groups_knockout', 'knockout')`; `alter table leagues add column format competition_format not null default 'league'`. A trigger refuses a change of `format` unless the league is PLANNED and has no match and no stage (`league_format_locked`, SQLSTATE 42501 like `league_start_date_locked`).
- `create type stage_kind as enum ('groups', 'knockout')`.
- `league_stages`: `id uuid pk`, `league_id uuid not null references leagues on delete cascade`, `kind stage_kind not null`, `position smallint not null check (position in (1, 2))`, `qualifiers_per_group smallint null check (between 1 and 7)`, `best_next_placed smallint null check (between 0 and 15)`, `playoff_qualifiers smallint null check (between 2 and 16)`, `third_place_match boolean not null default true`, `courts smallint not null default 2 check (between 1 and 8)`, `slot_minutes smallint not null default 50 check (between 30 and 180)`, `stage_break_minutes smallint not null default 15 check (between 0 and 120)`, `first_match_at timestamptz null`, `drawn_at timestamptz null`, `drawn_by uuid null references auth.users on delete set null` (current draw, S145 T11/T12; history in `league_draws`), `round_dates date[] null` (playoff), `auto_generate boolean not null default true` (playoff, S145 section 8), `finished_at_before_playoff timestamptz null` (set when a playoff reopens a FINISHED league, so removing it can restore FINISHED), `generated_at timestamptz null`, audit columns; `unique (league_id, position)`, `unique (league_id, kind)`.
- Stage shape trigger: `groups` only in a `groups_knockout` league at position 1; `knockout` at position 2 in `groups_knockout` or `league` (playoff), at position 1 in `knockout`.
- `league_groups`: `id`, `stage_id references league_stages on delete cascade`, `name text not null check (name ~ '^[A-P]$')`, `position smallint not null check (position between 1 and 16)`; `unique (stage_id, name)`. At most 16 groups per stage (A to P).
- Team freeze: a trigger on `teams` refuses insert and delete (and a change of `league_id`) in a league whose first stage has `drawn_at` (`tournament_teams_frozen`).
- `league_draws` (append-only draw log, S145 Q7): `id`, `stage_id references league_stages on delete cascade`, `number smallint not null` (1, 2, … per stage), `kind text check (kind in ('groups','seeding'))`, `options jsonb not null` (group count, seeded or protected team ids), `result jsonb not null` (groups with team ids and names at draw time, or the seed order), `drawn_at`, `drawn_by`, `reset_at null`, `reset_by null`, `reset_reason text null`; `unique (stage_id, number)`. A trigger refuses every update except setting the three reset columns once, and every delete except the league cascade. Same RLS as the other tables (readable where the league is visible, no client writes).
- `league_group_teams`: `team_id uuid pk references teams on delete cascade`, `group_id uuid not null references league_groups on delete cascade`, `pot smallint null check (pot = 1)`, `manual_rank smallint null check (manual_rank >= 1)` (orders only ties inside the group), `cross_rank smallint null check (cross_rank >= 1)` (orders only cross-group ties: the pool of the k best of one rank and the seed order within a rank). Trigger: team and group belong to the same league.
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

- [x] After the migration every existing league has `format = 'league'`; `lifecycle`, `standings`, `schedule_generation`, `referee_link_rpcs` and every other existing pgTAP file pass unchanged.
- [x] `format` changes only while PLANNED with no match (pgTAP).
- [x] A stage of the wrong kind or position for the format is refused; a second stage of the same kind is refused.
- [x] A match with a group of another league, or with a team outside its group, is refused; a match without stage stays valid.
- [x] `anon` reads stages, groups, group teams and nodes of a public league, not of a private one; a viewer reads them; nobody but the service role writes them directly (pgTAP RLS matrix).
- [x] After `drawn_at` is set, adding or deleting a team of that league is refused with `tournament_teams_frozen`.
- [x] Deleting a league cascades through stages, groups, group teams and nodes.

## Tests to write

- `supabase/tests/tournament_schema.test.sql`
- `supabase/tests/rls_tournament.test.sql`

## Open questions

- `round_dates date[]` for playoffs versus one row per round. Default: the array (at most 4 rounds for 16 qualifiers).

## Done when

- [x] `supabase test db` green; `supabase db reset` applies cleanly
- [x] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR

## Backtrack

- `league_stages` audit columns are `created_at`, `updated_at`, `created_by`, `updated_by` (the last two nullable, `on delete set null`). `handle_audit_fields` is not attached: it sets the audit columns from `auth.uid()` when there is one and otherwise expects the caller to supply them, and these tables are written by the service role and the S151 RPCs, which set `updated_at` and `updated_by` themselves. Owner accepted (2026-12-29).
- `bracket_nodes`: `home_source`, `away_source` and `league_draws.kind` are `not null`; the team columns and `next_node_id` / `loser_next_node_id` / `match_id` use `on delete set null`, so a league cascade has no ordering problem. `matches.stage_id` and `group_id` are `on delete restrict` as specified (the league cascade still works, covered in `tournament_schema.test.sql`).
- The format lock also refuses a change when the league leaves PLANNED in the same update (old and new status must be PLANNED), like `league_start_date_locked`, and a change while the league has any `league_stages` row (the stage shape depends on the format), not only while it has a match.
- `rpc_permissions.test.sql` lists RPCs, not tables, so it is unchanged. `supabase/tests/README.md` lists the two new tests (folder map rule).
- Extra guards (not in the spec list): `guard_league_stage_delete` (D5, below). All guard functions are security definer with `search_path = ''` and no API execute (invariant in `supabase/CLAUDE.md`).
- RLS and the no-write revoke cover five tables, `league_draws` included (Behaviour asks for the same RLS); the TLDR and the RLS bullet say four.
- Owner decision D4 (2026-12-29, "Draw needs clean list"): the team freeze has no exemption for declined S140 entries and the S140 cleanup `delete_declined_entries_on_leave_planned` is NOT replaced (no `team_is_placed_in_draw`). The freeze refuses insert and delete for every caller, the security definer RPCs included, except one path: the delete of a declined entry made by the S140 status trigger when the league starts (the delete runs nested in that trigger, `pg_trigger_depth() > 1`), so the start cron cannot be blocked. The API-role scope of the S124 guards was not used because the definer RPCs (`add_team_with_link_request`) would then bypass the freeze. **Hand-off to S151:** `draw_groups` and `draw_seeding` must refuse to run while the league has a pending or a declined invitation entry (an entry with `added_for_link`: pending request or `link_declined_at`), so a drawn league never holds one. pgTAP proves the cron path and the refusals.
- Behaviour F1 under D4: the owner's `revoke_team_link_request` after a draw cannot occur by construction once S151 refuses to draw with a pending entry. In S150 alone it raises `tournament_teams_frozen` (the delete of the added entry is refused and the whole revoke rolls back, the request stays pending); a pgTAP row pins this.
- Change of `teams.league_id`: `teams_guard_league_planned` (`team_league_immutable`) refuses it before the freeze, so the freeze no longer has an UPDATE branch (`before insert or delete`); a pgTAP row names the real guard.
- Owner decision D5 (2026-12-29): `league_draws` rows are deleted only by the league cascade. `league_stages_guard_delete` refuses the delete of a stage that has draw rows while its league exists (42501 `league_stage_has_draws`); a league delete removes the league row first, so the cascade passes. S151/S161 reset a draw through the `reset_*` columns.
- `matches.stage_id`, `group_id` and `court` are not writable by clients: the table-level INSERT and UPDATE grant on `matches` is replaced by a column list without them (S140 pattern, `teams`), so only the service role and the S151 RPCs set them. Later migrations that add a `matches` column must extend these lists.
- Bracket source codes use `[0-9]` ranges without zero or leading zero (`seed:[1-9][0-9]*`, `group:[A-P]:[1-9]`, `best:[1-9]:[1-9][0-9]*`, `table:`, `winner:[1-9]:[1-9][0-9]*`, `loser:`), so Unicode digits, `seed:0` and `seed:01` are refused; the spec's `\d` is replaced. The grammar is written twice (home and away) and the migration says to keep them in step.
- Limits for S151 (integrity not enforced by triggers, only the service role and the RPCs write these tables): moving a `league_group_teams` row to another group does not recheck existing group matches; `league_groups.stage_id` can be updated to a stage of another league or a knockout stage and a group can be created under a knockout stage; `bracket_nodes.home_team_id`, `away_team_id` and `winner_team_id` are not checked against the stage's league. The S151 RPCs must keep these true. Equivalent mutants (no input can fail them): `unique (league_id, kind)` is implied by `unique (league_id, position)` plus the shape trigger; the `not found` branch of the stage shape trigger is covered by the league foreign key; `position in (1, 2)` widened to `(1, 2, 3)` (the shape trigger refuses every other position); `new.stage_id is null` dropped from the group check of `guard_match_stage_consistency` (`g.stage_id = null` is never true). The mutant that drops `s.kind = 'groups'` there is killed by a row that puts a match in a group under a knockout stage (`match_group_invalid`).
- Owner decision 2026-12-29 (domain track S147): `league_group_teams.cross_rank smallint null check (cross_rank >= 1)` is added next to `manual_rank`. `manual_rank` orders only ties inside a group; `cross_rank` orders only cross-group ties (the pool of the k best of rank q+1 and the seed order within one rank). The scope of `set_manual_ranks` (group or cross) is left to S151.
- Owner decision 2026-12-29: at most 16 groups per stage. The schema enforces it twice: `league_groups.position` has `check (position between 1 and 16)` and the name rule `^[A-P]$` with `unique (stage_id, name)` allows 16 names; pgTAP fills 16 groups and refuses a 17th. S151 `draw_groups` also validates the group count (S151 run).
- Migrations renamed 2026-12-31 (coordinator request after `dev` gained `20261230100000_own_team_link_at_once.sql`, S165, already applied on the test project, so `supabase db push` would refuse older timestamps): the five v0.10 Track B migrations keep their order and move after it with `git mv`: `20261229130000_tournament_schema` -> `20261231100000` (S150), `20261229140000_match_rules` -> `20261231100100` (S158), `20261229150000_tournament_rpcs` -> `20261231100200` and `20261229150100_tournament_advancement` -> `20261231100300` (S151), `20261229160000_walkover` -> `20261231100400` (S160). Allowed because they were never applied outside the local stack; no SQL changed, only the file names and the references (supabase/CLAUDE.md, docs/rbac.md, docs/referee-app-contract.md, agent_docs/error-codes.md, the S160 spec, the pgTAP files and a comment in supabase_match_service.dart).
