# S124 Guard finished matches against delete and team changes

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S124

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

- [ ] Owner, admin, viewer, referee and anon cannot delete a FINISHED match (refusal or zero rows); a SCHEDULED match can still be deleted by owner and admin.
- [ ] The league delete by the owner and the profile deletion still work with FINISHED matches present.
- [ ] Swapping the teams of a FINISHED match is refused; for a SCHEDULED match it still works.
- [ ] An API insert of a FINISHED or scored match is refused; `generate_league_schedule` and the integration tests pass.
- [ ] `supabase test db`, `scripts/run_db_tests.sh` green; rollback SQL in the PR description.

## Tests to write

- `supabase/tests/finished_match_guards.test.sql`

## Open questions

None.

## Done when

The standard checklist; migration only added; production deploy approval stays with the owner and waits for the v0.7.0 sign-off.
