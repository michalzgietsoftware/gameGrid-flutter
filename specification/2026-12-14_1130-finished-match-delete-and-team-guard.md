# S124 Guard finished matches against delete and team changes

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S124

**Depends on:** `2026-12-06_1335a-one-time-result-entry-and-owner-correction.md`

## TLDR

S69 made the result of a FINISHED match one-time (only the owner corrects, with a reason). The S69 review found two ways around it that remain for owner and admin: deleting a FINISHED match (the delete cascades the audit log) and inserting a new one with another result, and swapping `home_team_id` and `away_team_id` with a plain update (not logged). This spec closes both in the database. Owner decision 2026-12-14.

## Goal

A FINISHED result can change only through `correct_match_result`, and every change leaves a log row.

## Non-goals

- No change of the correction RPC or the log table.
- No new UI. The existing "delete match" and team picker paths must keep working for matches that are not FINISHED.

## Behaviour

- `matches` BEFORE DELETE trigger: deleting a FINISHED match is refused for the API roles (`P0001 finished_match_protected`). A delete caused by a cascade (the league or the team is being deleted) stays allowed, with the same "parent row is gone" test as `teams_guard_league_planned` (S56); profile deletion and the league delete by the owner keep working. Decision to confirm in the Backtrack: the owner can still delete the whole league; the audit rows go with it.
- `matches` BEFORE UPDATE guard (extend `guard_finished_result` or add a sibling trigger): `home_team_id` and `away_team_id` of a FINISHED match cannot change (`result_already_submitted` style code `finished_match_teams_locked`), and `league_id` never changes.
- `matches` INSERT: the API roles may only insert a match with status `SCHEDULED` and no scores (a FINISHED match can only come from the result path). Check the `generate_league_schedule` function and the app insert path still work.
- The bypass for `correct_match_result` stays the GUC pattern of S69 (honoured only when `current_user` is not `authenticated` or `anon`).
- Existing S69 test that pins "owner deleting a FINISHED match is allowed" is changed on purpose and listed in the Backtrack.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_finished_match_guards.sql` | create | the triggers and the insert check |
| `supabase/tests/finished_match_guards.test.sql` | create | pgTAP matrix owner, admin, viewer, referee, anon; cascade cases; schedule generation; no state left behind |
| `supabase/tests/one_time_result_entry.test.sql` | change | the pinned delete assertion |
| `supabase/tests/rls_matrix.test.sql` | change | matches delete and insert cells that now differ |
| `supabase/CLAUDE.md`, `supabase/tests/README.md`, `agent_docs/supabase-rls-rbac.md`, `docs/rbac.md` | change | docs rule |

## Service API and Controller API

None. If a Dart caller deletes matches, map the new code to an existing conflict error; no new l10n keys unless a screen offers deleting a FINISHED match (then a key in both ARB files).

## l10n keys

None expected.

## Acceptance criteria

- [x] Owner, admin, viewer, referee and anon cannot delete a FINISHED match (refusal or zero rows); a SCHEDULED match can still be deleted by owner and admin.
- [x] The league delete by the owner and the profile deletion still work with FINISHED matches present.
- [x] Swapping the teams of a FINISHED match is refused; for a SCHEDULED match it still works.
- [x] An API insert of a FINISHED or scored match is refused; `generate_league_schedule` and the integration tests pass.
- [x] `supabase test db`, `scripts/run_db_tests.sh` green; rollback SQL in the PR description.

## Tests to write

- `supabase/tests/finished_match_guards.test.sql`

## Open questions

None.

## Done when

The standard checklist; migration only added; production deploy approval stays with the owner and waits for the v0.7.0 sign-off.

## Backtrack

Recorded during implementation (migration `20261214190000_finished_match_guards.sql`, tests `finished_match_guards.test.sql`, `one_time_result_entry.test.sql`, `match_result_log.test.sql`, `standings.test.sql`):

- Scope of the guards (decision): they apply when `current_user` is `authenticated` or `anon`, the same rule as the other guards. Maintenance as postgres or service_role is not guarded. A SECURITY DEFINER function runs as postgres, so it is outside these guards too; none of the referee RPCs or `correct_match_result` deletes, inserts or moves teams.
- Three sibling triggers, not an extension of `guard_finished_result`: `trigger_guard_finished_match_delete` (BEFORE DELETE), `trigger_guard_match_identity` (BEFORE UPDATE, team and league rules) and `trigger_guard_match_insert` (BEFORE INSERT). The S69 function and its trigger are unchanged, so the S69 correction bypass is untouched and the guard does not look at scores.
- Codes: `finished_match_protected` and `finished_match_teams_locked` (P0001), `match_insert_not_scheduled` (P0001). `league_id` change is `match_league_immutable` (42501), the same code class as `team_league_immutable`.
- Cascade: a delete is allowed when the league row is gone (the test of `teams_guard_league_planned`). The team-cascade branch of the spec is not implemented: `matches.home_team_id` and `away_team_id` are `references teams(id)` with no action, so a team that has matches cannot be deleted and no team cascade reaches a match. The archiving bypass (S54 `app.archiving_profile`) needs a non-client `current_user`, so under this guard it is outside the client path; `handle_profile_deletion` does not delete matches, and the test shows a profile deletion keeps a FINISHED match.
- The BEFORE INSERT guard runs before the RLS `with check`, so a refused FINISHED or scored insert gives P0001 for every actor, anon and stranger included (not 42501). Documented in `finished_match_guards.test.sql`.
- Deliberate test changes (the S69 pins encoded the bypass that S124 closes):
  - `one_time_result_entry.test.sql`: the owner's delete of a FINISHED match is now refused (`finished_match_protected`); the log row of that match stays (count 1). Plan unchanged (89).
  - `match_result_log.test.sql`: the owner's delete of a FINISHED match is refused; its log rows stay (count 2). Plan unchanged (26). The league-delete cascade case of the same file is unchanged and still passes.
  - `standings.test.sql`: the fixture inserted two FINISHED matches as the owner. A client insert of a FINISHED match is now refused, so the fixture inserts SCHEDULED rows and enters the two results by update (the allowed path). The asserted standings are unchanged. Plan unchanged (8).
- `rls_matrix.test.sql`: no cell changed (its matches are SCHEDULED, and its insert and move cells already gave the expected codes), so the file is untouched.
- Dart: no change. No Dart path deletes a match, moves its teams or inserts a result; schedule generation goes through `generate_league_schedule` (SCHEDULED rows). The codes are documented in `agent_docs/error-codes.md` (generic mappings), and no l10n key was added. The Dart DB integration suite (`scripts/run_db_tests.sh`) passes.
- Owner can still delete the whole league; the cascade removes its FINISHED matches and their audit rows (as in S69's residual note).
- Rollback SQL: `/tmp/claude-1000/-home-zgietmt-Documents-Development-gameGrid-flutter/d5513db4-9359-4c89-a6a1-2446e2115c65/scratchpad/s124_rollback.sql` (drops the three triggers and functions). It was applied on the local stack and the stack was reset afterwards.
- Review notes (minor, left on purpose): (1) the matrix cells of `finished_match_guards.test.sql` compare the SQLSTATE only (the helper `pg_temp.attempt` returns `error:<sqlstate>`), so for the delete, swap and insert cells an unrelated P0001 would pass; the message is asserted for the owner cases and in `one_time_result_entry.test.sql` and `match_result_log.test.sql`. Tighten by returning `error:<sqlstate>:<message>` when the file is next touched. (2) A single UPDATE of a SCHEDULED match that changes the teams and sets status FINISHED with scores succeeds by design: the team lock needs OLD.status = FINISHED, and choosing the teams together with the first result is not worse than choosing them before it. (3) SECURITY DEFINER functions run as postgres and are outside these guards (the guards apply to authenticated and anon); none of the current definer functions deletes or inserts matches or moves teams (checked in the review: abort_live_match, set_match_stats_status, start_match, submit_match_result, push_match_live, claim_match_referee, create_referee_invite, correct_match_result), so a future definer RPC that does must enforce the same rules itself.
