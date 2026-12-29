# S151 Tournament RPCs, knockout advancement, lifecycle and result locks

**Status:** Draft | **Release:** v0.10.0 Teams & managers | **ID:** S151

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
| `configure_stage(p_league_id, p_kind, p_settings jsonb)` | PLANNED; for a playoff (`league` format) any state but archived, while the bracket does not exist | insert or update the stage row; on a FINISHED league: store `finished_at_before_playoff`, set STARTED, clear `finished_at`, then generate the bracket (S157 function) | `league_state_forbids_stage`, `stage_shape_invalid` |
| `remove_stage(p_league_id, p_kind)` | no match of the stage has started or finished | delete nodes, SCHEDULED stage matches and the stage; a reopened league goes back to FINISHED with `finished_at_before_playoff` | `stage_in_use` |
| `draw_groups(p_league_id, p_group_count, p_seeded uuid[])` | PLANNED, `groups_knockout`, not drawn yet, at least 4 teams | the one-time draw of S145 section 3 (`gen_random_bytes`, seeded teams first, one per group); creates groups and group teams; sets `drawn_at`, `drawn_by`; appends the `league_draws` row with options and full result; returns the groups | `already_drawn`, `groups_invalid` |
| `draw_seeding(p_league_id, p_protected uuid[])` | PLANNED, `knockout`, not drawn yet | one-time draw of the seed order (protected teams first, in drawn order); stores it; sets `drawn_at`, `drawn_by`; appends the `league_draws` row; the app builds the bracket from it (S148) | `already_drawn` |
| `generate_group_schedule(p_league_id, p_matches jsonb)` | PLANNED, groups drawn | replace SCHEDULED group matches with the given ones (`group_id`, `court`, `scheduled_at`) | `group_schedule_invalid` |
| `set_manual_ranks(p_league_id, p_ranks jsonb)` | bracket not generated | set `manual_rank` (groups) or a playoff tie order | `group_stage_locked` |
| `generate_bracket(p_league_id, p_nodes jsonb)` | `groups_knockout`: every group match FINISHED; `knockout`: PLANNED and seeding drawn (round-1 seeds must follow the drawn order); playoff: every regular match FINISHED | insert nodes, resolve byes, create round-1 matches (and round-2 matches already complete through byes), set `generated_at` | `stage_not_ready`, `bracket_invalid` |
| `delete_bracket(p_league_id)` | no knockout match started or finished | delete nodes and SCHEDULED knockout matches, clear `generated_at` | `knockout_started` |

Bracket checks in `generate_bracket`: node count and links form a full binary tree of size `2^r`; every team is a team of the league and appears once in round 1 (or as a bye winner); for `groups_knockout` the teams are exactly `Q` group teams; byes only against seeds.

Advancement trigger `advance_knockout_winner` (after update of `status`, `home_score`, `away_score` on `matches`, for rows with a knockout `stage_id` that become FINISHED): set the node's `winner_team_id`; write the winner into the next node slot and the loser into the third place node for semifinals; when a node has both teams and no match, insert the match (`stage_id`, `scheduled_at = coalesce(planned_at, now())`, `court`). On a correction that changes the winner (allowed only by the lock below), replace the team in the next node and in its SCHEDULED match in place.

Lifecycle: `update_league_status_from_matches()` (redefined in a new migration): when the league has a `knockout` stage, FINISHED requires the final node's match FINISHED and, if `third_place_match`, the third place match FINISHED; otherwise the S71 rule. The S132 PLANNED to STARTED rule is unchanged (the `knockout` format starts with its round-1 matches).

Locks (trigger `guard_tournament_results`, before update of the score columns on FINISHED matches, before the S69 correction path):

- a group match when the knockout stage has `generated_at`: `group_stage_locked`;
- a regular league match when a playoff bracket exists: `group_stage_locked`;
- a knockout match when its next node's match (or the third place match) has `started_at`, a result or status FINISHED: `knockout_result_locked`.

`generate_league_schedule` (redefined): refuses a league whose format is not `league` (`use_tournament_rpc`), and deletes only matches with `stage_id is null`.

All errors raise SQLSTATE 42501 or 23514 with the code as the message, like S132; `agent_docs/error-codes.md` lists them.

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

- [ ] A viewer, a stranger and `anon` get permission errors from every RPC; owner and admin succeed in the right state (pgTAP).
- [ ] 15 teams, 4 groups: `draw_groups` creates 4, 4, 4, 3 (the sizes of `test/contract/group_sizes_vectors.json`), seeded teams in different groups, `drawn_at` set; a second call returns `already_drawn`; 6 groups is refused; generating the bracket before the last group match is refused.
- [ ] Statistical check (pgTAP, 500 draws in a rolled-back loop): every team reaches every group.
- [ ] A knockout bracket whose round-1 seeds do not follow the drawn order is refused (`bracket_invalid`).
- [ ] 5-team knockout: 3 byes resolved at generation, one round-1 match, the round-2 matches with two bye winners exist at once; finishing all matches up to the final finishes the league; with third place on, the league waits for that match too.
- [ ] A result submitted by an approved referee proposal (S65 path) advances the winner like an owner entry.
- [ ] Correcting a quarterfinal before the semifinal starts swaps the team in the semifinal match, keeping its id; after the semifinal starts it is refused with `knockout_result_locked`.
- [ ] Correcting a group result after `generate_bracket` is refused; after `delete_bracket` it works again; `delete_bracket` is refused once a knockout match started.
- [ ] A `league` with a configured playoff stays STARTED after its last regular match, and finishes after the playoff final.
- [ ] A playoff added to a FINISHED league sets it STARTED with `finished_at` null; removing it before a playoff match starts restores FINISHED and the old `finished_at`; an archived league is refused.
- [ ] `generate_league_schedule` on a tournament is refused; on a league it never deletes playoff matches.
- [ ] All existing pgTAP files pass.

## Tests to write

- `supabase/tests/tournament_rpcs.test.sql`
- `supabase/tests/tournament_advancement.test.sql`
- `supabase/tests/lifecycle.test.sql` (extended)

## Open questions

- Referee assignment for a match created by advancement. Default: none; the owner assigns as for any match. A "copy the referee of the feeding match" rule is Backlog.

## Done when

- [ ] `supabase test db` green; `supabase db reset` applies cleanly
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
