# S151 Tournament RPCs, knockout advancement, lifecycle and result locks

**Status:** Done | **Release:** v0.10.0 Teams & managers | **ID:** S151

**Depends on:** `2026-12-06_1146-lifecycle-trigger-edge-cases.md`, `2026-12-06_1335a-one-time-result-entry-and-owner-correction.md`, `2026-12-06_1420-referee-result-submission.md`, `2026-12-14_1130-finished-match-delete-and-team-guard.md`, `2026-12-29_1125-tournament-schema-and-rls.md`

## TLDR

The write side of tournaments: security definer RPCs for owners and admins to configure stages, save groups, generate the group schedule, store the bracket built in the app and undo it, and record manual tie decisions; a trigger that moves the winner (and a semifinal loser) to the next node and creates the next match when both teams are known; the new finish rule (a league with a knockout stage finishes after its final); and the locks on result correction from S145 section 6. The existing `generate_league_schedule` stops deleting tournament and playoff matches.

## Goal

1. RPCs, each `security definer`, `set search_path = ''`, checking `has_league_role(league, owner|admin)` and the league state; execute granted to `authenticated` only.
2. Advancement trigger on knockout matches.
3. `update_league_status_from_matches()` new FINISHED rule; S132 start rule unchanged.
4. Correction and undo locks.

## Non-goals

- No ranking in SQL: the app sends the seeds it computed (S147, S148). The owner and admins are trusted with pairings, as they already are with `generate_league_schedule`; the RPC checks structure and membership, not the ranking (S145 section 1).
- No notifications for new knockout matches (referee assignment stays manual).

## Legacy behaviour reference

NEW. Extends S71 (finish rule), S69 (correction), S65 (approved proposals write results through the same path, so they advance too), S124 (finished matches guard).

## Behaviour

| RPC | State required | Effect | Errors |
|---|---|---|---|
| `configure_stage(p_league_id, p_kind, p_settings jsonb)` (see Backtrack for the state windows) | PLANNED; for a playoff (`league` format) any state but archived, while the bracket does not exist | insert or update the stage row; on a FINISHED league: store `finished_at_before_playoff`, set STARTED, clear `finished_at`, then generate the bracket (S157 function) | `league_state_forbids_stage`, `stage_shape_invalid` |
| `remove_stage(p_league_id, p_kind)` (see Backtrack: a drawn tournament keeps its knockout stage) | no match of the stage has started or finished | delete nodes, SCHEDULED stage matches and the stage; a reopened league goes back to FINISHED with `finished_at_before_playoff` | `stage_in_use` |
| `draw_groups(p_league_id, p_group_count, p_seeded uuid[])` | PLANNED, `groups_knockout`, not drawn yet, 4 to 64 teams, at most 16 groups, no pending or declined invitation entry | the draw of S145 section 3 (`gen_random_bytes`, seeded teams first, one per group), only when the knockout stage is configured and its `qualifiers_per_group` and `best_next_placed` fit the planned group sizes (S145 section 4); creates groups and group teams; sets `drawn_at`, `drawn_by`; appends the `league_draws` row with options and full result; returns the groups | `already_drawn`, `groups_invalid`, `draw_invitations_open` |
| `draw_seeding(p_league_id, p_protected uuid[])` | PLANNED, `knockout`, the knockout stage exists, not drawn yet | draw of the seed order (protected teams first, in drawn order); stores it; sets `drawn_at`, `drawn_by`; appends the `league_draws` row; the app builds the bracket from it (S148) | `already_drawn` |
| `generate_group_schedule(p_league_id, p_matches jsonb)` | PLANNED, groups drawn | replace SCHEDULED group matches with the given ones (`group_id`, `court`, `scheduled_at`) | `group_schedule_invalid` |
| `set_manual_ranks(p_league_id, p_scope text, p_ranks jsonb)` | groups drawn, bracket not generated | scope `group`: set `manual_rank` (ties inside one group); scope `cross`: set `cross_rank` (ties between groups: the pool of the k best of rank q+1 and the seed order within one rank); scope `playoff` (league format): store the owner's order of tied playoff teams as one ordered list on the playoff stage (`league_stages.playoff_tie_order`, best first, every call replaces the list; frozen once the playoff bracket exists); `p_ranks` is `[{team_id, rank}]`, a null rank clears | `group_stage_locked`, `ranks_invalid`, `stage_not_ready` |
| `generate_bracket(p_league_id, p_nodes jsonb)` | `groups_knockout`: every group match FINISHED; `knockout`: PLANNED and seeding drawn (round-1 seeds must follow the drawn order); playoff: every regular match FINISHED | insert nodes, resolve byes, create round-1 matches (and round-2 matches already complete through byes), set `generated_at` | `stage_not_ready`, `bracket_invalid` |
| `delete_bracket(p_league_id)` | no knockout match started or finished | delete nodes and SCHEDULED knockout matches, clear `generated_at` | `knockout_started` |

Bracket checks in `generate_bracket`: node count and links form a full binary tree of size `2^r`; every team is a team of the league and appears once in round 1 (or as a bye winner); for `knockout` round 1 follows the standard seeding positions of S145 section 5 over the drawn order (seed 1 and seed 2 can meet only in the final) and byes meet the top seeds; for `groups_knockout` the teams are exactly `Q` group teams (the app's pairing is trusted, S145 T17); a playoff holds exactly N teams at the standard positions with the labels `table:n` (distinct places 1 to N, byes against the top places); a third place node exists only when `third_place_match` is on and round 1 holds at least 4 teams (with 3 qualifiers there is one semifinal loser: no third place match, owner decision 2026-12-30).

Advancement trigger `advance_knockout_winner` (after update of `status`, `home_score`, `away_score` on `matches`, for rows with a knockout `stage_id` that become FINISHED): set the node's `winner_team_id`; write the winner into the next node slot and the loser into the third place node for semifinals; when a node has both teams and no match, insert the match (`stage_id`, `scheduled_at = coalesce(planned_at, now())`, `court`). On a correction that changes the winner (allowed only by the lock below), replace the team in the next node and in its SCHEDULED match in place.

Lifecycle: `update_league_status_from_matches()` (redefined in a new migration): when the league has a `knockout` stage, FINISHED requires the final node's match FINISHED and the third place match FINISHED when the bracket has a third place node; otherwise the S71 rule. The S132 PLANNED to STARTED rule is unchanged (the `knockout` format starts with its round-1 matches).

Locks (trigger `guard_tournament_results`, before update of the score columns on FINISHED matches, before the S69 correction path):

- a group match when the knockout stage has `generated_at`: `group_stage_locked`;
- a regular league match when a playoff bracket exists: `group_stage_locked`;
- a knockout match when its next node's match (or the third place match) has `started_at`, a result or status FINISHED: `knockout_result_locked`.

`generate_league_schedule` (redefined): refuses a league whose format is not `league` (`use_tournament_rpc`) and a league whose playoff bracket exists (`group_stage_locked`), and deletes only matches with `stage_id is null`.

All errors raise SQLSTATE 42501, 23514 or P0002 (`stage_not_found`) with the code as the message, like S132; `agent_docs/error-codes.md` lists them.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_tournament_rpcs.sql` | create | RPCs and `generate_league_schedule` change |
| `supabase/migrations/<ts+1>_tournament_advancement.sql` | create | advancement trigger, lifecycle rule, locks |
| `supabase/tests/tournament_rpcs.test.sql` | create | each RPC: roles, states, errors |
| `supabase/tests/tournament_advancement.test.sql` | create | 5-team and 8-team brackets end to end, byes, third place, correction and undo |
| `supabase/tests/lifecycle.test.sql` | change | finish rule with a knockout stage |
| `agent_docs/error-codes.md`, `supabase/CLAUDE.md`, `docs/referee-app-contract.md` (one note: knockout matches appear later, contract unchanged) | change | docs |

## Service API

None (S152).

## Controller API

None.

## l10n keys

None (S152 maps the codes).

## Acceptance criteria

- [x] A viewer, a stranger and `anon` get permission errors from every RPC; owner and admin succeed in the right state (pgTAP).
- [x] 15 teams, 4 groups: `draw_groups` creates 4, 4, 4, 3 (the sizes of `test/contract/group_sizes_vectors.json`), seeded teams in different groups, `drawn_at` set; a second call returns `already_drawn`; 6 groups is refused; generating the bracket before the last group match is refused.
- [x] Statistical check (pgTAP, 500 draws in a rolled-back loop): every team reaches every group.
- [x] A knockout bracket whose round-1 seeds do not follow the drawn order is refused (`bracket_invalid`).
- [x] 5-team knockout: 3 byes resolved at generation, one round-1 match, the round-2 matches with two bye winners exist at once; finishing all matches up to the final finishes the league; with third place on, the league waits for that match too.
- [x] A result submitted by an approved referee proposal (S65 path) advances the winner like an owner entry.
- [x] Correcting a quarterfinal before the semifinal starts swaps the team in the semifinal match, keeping its id; after the semifinal starts it is refused with `knockout_result_locked`.
- [x] Correcting a group result after `generate_bracket` is refused; after `delete_bracket` it works again; `delete_bracket` is refused once a knockout match started.
- [x] A `league` with a configured playoff stays STARTED after its last regular match, and finishes after the playoff final.
- [x] A playoff added to a FINISHED league sets it STARTED with `finished_at` null; removing it before a playoff match starts restores FINISHED and the old `finished_at`; an archived league is refused.
- [x] `generate_league_schedule` on a tournament is refused; on a league it never deletes playoff matches.
- [x] All existing pgTAP files pass.

## Tests to write

- `supabase/tests/tournament_rpcs.test.sql`
- `supabase/tests/tournament_advancement.test.sql`
- `supabase/tests/lifecycle.test.sql` (extended)

## Open questions

- Referee assignment for a match created by advancement. Default: none; the owner assigns as for any match. A "copy the referee of the feeding match" rule is Backlog.

## Done when

- [x] `supabase test db` green; `supabase db reset` applies cleanly
- [x] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR

## Backtrack

- `set_manual_ranks` has a scope argument (owner decision 2026-12-29, relayed from the domain track S147): `set_manual_ranks(p_league_id, p_scope, p_ranks)`, scope `group` writes `manual_rank`, scope `cross` writes `cross_rank`; same lock (`group_stage_locked` once the bracket exists). A rank repeated inside one call is not refused (only a team twice is); the domain decides what equal ranks mean.
- Playoff tie order (operator decision 2026-12-30, review fix of D1): scope `playoff` stores the owner's order of tied teams of a league playoff in the new column `league_stages.playoff_tie_order uuid[]` of the playoff (knockout) stage, added by the S151 migration (written only by the RPC; the S150 read RLS of `league_stages` applies). Every call replaces the whole list: teams ordered by `rank`, then team id; a null rank leaves a team out, an empty list clears the column (null); the return value is the list length. Needs the league format and a configured playoff stage (`stage_not_ready` without), refuses once the playoff bracket exists (`group_stage_locked`), teams must belong to the league (`ranks_invalid`). S157 reads `league_stages.playoff_tie_order` (first team = best) when it ranks the table: teams tied on every rule are ordered by this list, then by the rules of S145; the column is not a ranking by itself.
- Owner decision S150 D4: `draw_groups` and `draw_seeding` raise `draw_invitations_open` (42501) while the league has a declined entry or an entry added for a link request with a pending request.
- Owner decision 2026-12-29: `draw_groups` refuses more than 16 groups, and every count the S145 section 3 size rule refuses, with `groups_invalid`; also fewer than 4 or more than 64 teams (S145 T4). `draw_seeding` refuses team counts outside 4 to 64 and bad protected lists with the new code `seeding_invalid` (not in the spec list).
- The shared vectors `test/contract/group_sizes_vectors.json` (S146) are not on this branch: `tournament_group_sizes` implements the S145 section 3 rule in SQL (base = n / g, extra = n mod g, the first extra groups get base + 1; valid when 3 <= base and (base + 1 <= 8 or (extra = 0 and base <= 8))); pgTAP pins 15/4 = 4,4,4,3 and the table of S145. The shared-vector check follows when the branches meet.
- S157 (the SQL ranking and bracket function) does not exist yet: `configure_stage` on a FINISHED league reopens it (STARTED, `finished_at` null, `finished_at_before_playoff` stored) and does NOT generate the bracket; the automatic generation follows in S157. The owner or admin generates the bracket with `generate_bracket`.
- Extra RPC behaviour and codes: `configure_stage` takes `p_kind stage_kind` and returns the stage row; keys: `qualifiers_per_group`, `best_next_placed`, `playoff_qualifiers`, `third_place_match`, `courts`, `slot_minutes`, `stage_break_minutes`, `first_match_at`, `round_dates`, `auto_generate`, `match_rules` (absent keys stay, null clears the nullable ones). A tournament groups stage is configured while PLANNED; the knockout stage of a tournament while PLANNED or STARTED until the bracket exists (review fix: a started tournament must be able to correct q and k), a playoff in any state but archived; q and k are checked against the drawn groups. `draw_groups` creates the groups stage with defaults and `draw_seeding` needs the knockout stage to exist (both refuse with `stage_not_ready` without a configured knockout stage; `draw_groups` also refuses q and k that do not fit the planned group sizes with `stage_shape_invalid`: 1 <= q <= smallest size - 1, 0 <= k <= groups - 1, groups * q + k >= 2); both return jsonb (groups, or seeds); the seed order is stored in `league_draws.result.seeds` (the stage has no column for it), `generate_bracket` reads the latest draw that is not reset. `generate_group_schedule` takes `{group_id, home_team_id, away_team_id, scheduled_at, court}` and returns the count. `generate_bracket` takes `{round, position, kind, home_source, away_source, home_team_id, away_team_id, next {round, position, slot}, loser_next {...}, planned_at, court}` (the shape of the S148 `BracketNode`) and returns `{stage_id, nodes, matches, byes}`. `remove_stage` raises `stage_not_found` (P0002) and refuses a stage that has a draw log (`stage_in_use`, the S150 D5 log stays). New codes not in the spec table: `stage_not_ready` is also raised for a bracket that exists already or is missing, `stage_not_found`, `ranks_invalid`, `seeding_invalid`, `draw_invitations_open`, `knockout_result_invalid`, `stage_match_protected`, `not_authenticated`, `not_league_admin`.
- `generate_bracket` state: `knockout` also accepts a STARTED league (a start date that passed starts the league with the round 1 matches; after `delete_bracket` the bracket can be built again); a FINISHED league is refused. `delete_bracket` leaves the league status as it is (a `knockout` league that the date started stays STARTED).
- Extra database guard (not in the spec list): `guard_stage_match_changes` refuses delete and team change of a stage match for `authenticated` and `anon` (`stage_match_protected`), so the bracket and the group schedule can be changed only through the RPCs. `advance_knockout_winner` refuses a knockout match finished without a winner (`knockout_result_invalid`).
- `update_league_status_from_matches` stays security invoker (as before) and reads `league_stages`, `bracket_nodes` and `matches` as the caller; a first version with a security definer helper needed an API execute grant and was dropped.
- The S150 hand-off limits hold: the RPCs insert group teams only inside `draw_groups` (never move one), create groups only under the groups stage, and write node teams only from teams of the league (checked); pgTAP rows refuse a team of another group, of another league, and a groups stage in a knockout league.
- Known limit: `league_standings` (S158) still sums every match of a league, including group and knockout matches of a tournament; the app standings for tournaments come from the domain track (S147). Not changed here.
- Spec Status and the roadmap row were set to Done by the orchestrator on 2026-12-30.
- Not in the spec file list, edited by this change: `supabase/tests/README.md` (the tests map) and two duplicate migration lines removed from `supabase/CLAUDE.md` (`20261222140000` and `20261222160000` stay listed once).
- Iteration 2 fix, replaced by review fixes 2 item A: the finish rule once skipped a third place node fed by a bye node; now such a node cannot exist, so the rule is the plain one (the final, and the third place match when the node exists). `remove_stage` re-applies the S71 rule (a STARTED league without a knockout stage whose matches are all FINISHED goes to FINISHED, `finished_at = greatest(now(), start_date + 1s)`) when no `finished_at_before_playoff` was stored.
- `generate_bracket` checks the standard positions and that byes sit against the top seeds only for `knockout` (`seed:n`) and the playoff (`table:n`, review fixes 2); for `groups_knockout` the qualifier order is the app's group ranking (a non-goal of S151), so the bye placement is not checked there.
- Review fixes (operator 2026-12-30, "Fix all three", "Accept D2-D7"): (1) `remove_stage` refuses the knockout stage of a tournament that is drawn or not PLANNED (`stage_in_use`); the two uncommitted S151 migrations were edited in place (they are not applied outside the local stack). (2) `generate_bracket` for `knockout` now checks the standard seeding positions (S145 section 5); `groups_knockout` keeps the app's pairing (S145 T17) and checks only that there are Q teams (g * q + k), each drawn into a group of the stage (which teams qualify is the app's). (3) Playoff `table:n` places must be distinct and in 1 to N; seed and place numbers are never cast from caller text (`bracket_invalid`, not 22003). (4) `generate_league_schedule` refuses a league whose playoff bracket exists (`group_stage_locked`); a direct client insert of a stage-less match into a tournament is refused by the new guard (see the review fixes 2 item B); into a league whose playoff bracket exists it is refused too (`group_stage_locked`, review fixes 3, like `generate_league_schedule`; before that only the result lock `guard_tournament_results` protected the frozen table). (5) The archived-league refusal moved into `tournament_admin_league` (one place); the draws share `tournament_open_draw`, `tournament_log_draw` and `tournament_league_team_ids`; `tournament_shuffle` is polymorphic. (6) The S71 finish decision stays in two places (`update_league_status_from_matches` and `remove_stage`): a shared helper would be called by the invoker trigger and so needs an API execute grant (see above). (7) Not covered by a row: the FINISHED refusal in `generate_bracket` (M18) is unreachable (a FINISHED league has no ungenerated knockout stage, and a generated stage is refused first); the repeated checks in the two group-schedule and rank payload readers (clean-code nit) stay as they are.
- Review fixes 2 (operator 2026-12-30, "Fix A and B (Recommended)", "Accept D1-D3 (Recommended)"; the two S151 migrations were edited in place, they are uncommitted):
  - A. Owner decision 2026-12-30, recorded on the domain track (S148 D1, S145 T10 corrected there, not edited here): "With 3 qualifiers (a bracket of 4 with one bye) there is only one semifinal loser, so there is no third place match." `generate_bracket` requires a third place node only when `third_place_match` is on and round 1 holds at least 4 teams (Q >= 4) and refuses it for Q = 3 and Q = 2 (`bracket_invalid`); the bye-feeder clause of the finish rule is removed (a third place node exists only where it can fill). The pgTAP test H became: Q = 3, third place on, no third place node accepted, the final finishes the league; a bracket with the node is refused. S145 and S148 are corrected on the domain track.
  - B. `guard_tournament_match_insert` (BEFORE INSERT on `matches`, security invoker): an insert without a stage by `authenticated` or `anon` into a league whose format is not `league` raises `use_tournament_rpc` (42501); the S151 RPCs run as the owner and still insert stage matches. This closes one path to the stuck state of the former D4 (a stage-less insert started an undrawn tournament and blocked its draw for good); the status path is closed by review fixes 3 item C1. Not in the spec list: the committed `tests/rls_tournament.test.sql` row "the owner still inserts a plain match" (a groups_knockout league) now expects `error:42501`.
  - Playoff round 1 is checked at the standard positions like `seed:n` (`tournament_place_side_ok`; it replaces the distinct, range and bye checks, which it implies). Mutant rows added: X21, X28, X8, X35.
  - Hand-off for S157 (specification/2026-12-29_1152-playoff-auto-generation-in-db.md, not edited here): order fully tied playoff teams by `league_stages.playoff_tie_order` (a league has no `manual_rank`, which sits on `league_group_teams`), never by `manual_rank`; create no third place node for N = 3. Hand-off for S152 (specification/2026-12-29_1135-tournament-service-and-models.md, not edited here): `setManualRanks` passes the scope (`group`, `cross` or `playoff`).
  - Clean-code and repo-rules minors: fixed the docs sentences (supabase/CLAUDE.md, spec line 54 and the table), the duplicated round 1 queries (replaced by the place check), `tournament_group_sizes` computed once in `draw_groups`, one lock test in `guard_tournament_results`, test names and a comment. Not changed: the shared "bracket exists" predicate across files (invoker functions would need an execute grant, see item 6 above). Record bookkeeping (empty prose sections, ledger rule for `supabase db lint`, operator decision fields) is the orchestrator's.
- Review fixes 3 (operator 2026-12-30, "Fix all in a 3rd run (Recommended)", "Accept D1 and D2 (Recommended)"; the two S151 migrations were edited in place, they are uncommitted):
  - C1. A league whose format is not `league` cannot leave PLANNED until its first stage is drawn and its first matches exist (groups_knockout: groups drawn with a group match; knockout: seeding drawn with a bracket match). `tournament_start_ready(league)` (security invoker, stable, execute for authenticated and service_role) is the predicate; `guard_tournament_start` (BEFORE UPDATE OF status on `leagues`, every writer) raises `stage_not_ready` (42501) for `transition_league_status_safe` and a direct client update; `transition_planned_leagues_to_started` (the S132 cron) and `update_league_status_from_matches` test the predicate and simply do not start the league. For a knockout league the test is "drawn and has a stage match" and not `generated_at`, because `generate_bracket` creates the round 1 matches before it sets `generated_at` (the match trigger must be able to start the league then). Not in the spec list: the committed S150 test `tests/tournament_schema.test.sql` now gives the two fixture matches of the drawn tournaments a `stage_id` (a stage-less match does not make a drawn tournament ready); the fixtures of `tournament_rpcs.test.sql` that start an undrawn tournament switch the guard off for one update.
  - C2. `tournament_bracket_problem` accepts the S148 shape (S148: "Round-1 bye nodes carry no match; their team is already placed in the round-2 node"): a round 2 side fed by a round 1 bye node is either `winner:1:p` without a team (as before) or carries the source and the team id of that bye team; `generate_bracket` does not overwrite it (`tournament_set_node_slot` finds the same team). Any other team or source on such a side is `bracket_invalid`; from round 3 on only `winner:r:p` without a team.
  - C3. `guard_tournament_match_insert` also refuses a stage-less insert by an API role into a league whose playoff bracket exists (`group_stage_locked`, like `generate_league_schedule`); Backtrack item (4) above is corrected.
  - C4. Rows added for the mutants M15 (swapped playoff home sides) and M9 (the insert guard on a `knockout` league); `v_r >= 2` dropped from the third place rule (equivalent, `v_q >= 4` implies it); the comments of `generate_bracket` and the finish rule, `supabase/CLAUDE.md` and `supabase/tests/README.md` say "when the bracket has a third place node".
  - Review fixes 3, iteration 2 (verifier findings C2e, C2c, C1f). Rows added: a round 2 side fed by a real match that carries a team, and a third place node that carries a team, are refused with `bracket_invalid`; a knockout with the seeding drawn but no bracket is not started by the cron and a direct status update raises `stage_not_ready`. Mutants (drop `s.team is null`, drop the third place team check) are killed.
