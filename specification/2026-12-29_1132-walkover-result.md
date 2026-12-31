# S160 Walkover result

**Status:** Done | **Release:** v0.10.0 Teams & managers | **ID:** S160

**Depends on:** `2026-12-06_1335a-one-time-result-entry-and-owner-correction.md`, `2026-12-29_1127-match-rules-schema-and-contract.md`, `2026-12-29_1130-tournament-rpcs-and-advancement.md`

## TLDR

Owner decision 2026-12-29 (S145 Q4, T16): when a team does not show up, the owner or an admin records a walkover for the other team. The match becomes FINISHED with a full win for that team (3:0, or 2:0 when the match rules say two sets to win), every set counts 25:0 for the small points, and the match is marked "w.o." everywhere. It works in leagues, tournament groups and the knockout bracket (the winner advances as after any result).

## Goal

1. `matches.walkover boolean not null default false` (new migration).
2. RPC `record_walkover(p_match_id, p_winner_team_id)` (owner, admin; the match is SCHEDULED and not started): sets the score to `sets_to_win : 0` from the effective rules (S158), `set_scores` with `sets_to_win` sets of 25:0, `walkover = true`, status FINISHED; writes the S70 result log with source `walkover`. A started match (referee live) is refused (`match_started`); the referee's live row, if any, stays untouched.
3. Undo: the S69 owner correction may clear a walkover (back to SCHEDULED) or replace it by a real result, under the same locks as any result (S151 group and knockout locks).
4. Standings and ranking: a walkover counts as a normal win with those sets and points (3 points for the winner, 0 for the other); S147 and S157 need no special case because the stored scores are complete.
5. UI: in the match menu (owner, admin) "Walkover" with a choice of the winner and a confirmation; the "w.o." badge (`walkoverBadge`, defined in S153) in the match row, the match page and the public match page.

## Non-goals

- No penalty points, no withdrawal of a team from the whole tournament, no automatic walkover for later matches of the absent team.
- No walkover from VolleyRef (the referee app has no such action; Backlog if needed).

## Legacy behaviour reference

NEW. Extends S69 (correction), S70 (result log source).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_walkover.sql` | create | column, RPC, log source, correction path |
| `supabase/tests/walkover.test.sql` | create | roles, states, scores per rules, advancement, undo |
| `lib/models/match.dart`, `lib/services/match_service.dart`, `lib/services/supabase/supabase_match_service.dart`, `test/fakes/fake_match_service.dart` | change | `walkover`, `recordWalkover` |
| `lib/pages/league/walkover_dialog.dart`, `lib/pages/league/match_row.dart` | create / change | action and badge |
| public match page | change | badge (the bracket node shows it through S153's `walkover` field, set by S155) |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `test/pages/league/walkover_dialog_test.dart`, `test/services/supabase/supabase_match_service_test.dart` | create / change | tests |

## Service API

```dart
Future<Result<Match>> recordWalkover(String matchId, String winnerTeamId); // MatchService
Future<Result<Match>> clearWalkover(String matchId, {required String reason}); // owner, S160 follow-up (operator D1)
Future<Result<int>> setsToWin(String matchId); // get_match_rules, for the dialog text (operator D3)
```

## Controller API

The existing schedule controller gets `recordWalkover`, `clearWalkover` and `setsToWin`, with the error mapping.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `walkoverAction` | Walkover | Walkower |
| `walkoverTitle` | Record a walkover | Wpisz walkower |
| `walkoverWinner` | Team that wins | Drużyna, która wygrywa |
| `walkoverBody` | The match ends {score} for {team}, every set 25:0. | Mecz kończy się wynikiem {score} dla drużyny {team}, każdy set 25:0. |
| `walkoverBodyNoScore` | The match ends as a walkover for {team}, every set 25:0. | Mecz kończy się walkowerem dla drużyny {team}, każdy set 25:0. |
| `walkoverClearAction` | Clear walkover | Cofnij walkower |
| `walkoverClearTitle` | Clear the walkover | Cofnij walkower |
| `walkoverClearBody` | The match goes back to scheduled and its result is removed. In a knockout the winner leaves the next round and the match there is removed. | Mecz wraca do rozegrania, a jego wynik zostaje usunięty. W fazie pucharowej zwycięzca opuszcza kolejną rundę, a mecz w niej zostaje usunięty. |
| `walkoverCleared` | Walkover cleared. | Walkower cofnięty. |
| `conflictWalkoverNextMatchAssigned` | The next match already has a referee. Remove the referee first. | Następny mecz ma już przypisanego sędziego. Najpierw usuń sędziego. |

## Acceptance criteria

- [x] Best of 5: walkover gives 3:0 with three 25:0 sets; best of 3: 2:0 with two 25:0 sets; standings give 3 and 0 points (pgTAP and Dart).
- [x] In a knockout match the walkover winner advances and the next match is created (S151 trigger).
- [x] Viewer, stranger and `anon` are refused; a started match is refused with `match_started`.
- [x] The S69 correction clears a walkover under the S151 locks; the result log has rows with source `walkover`.
- [x] The "w.o." badge shows in the match row, the match page and the public match page (widget tests, EN and PL).

## Tests to write

- `supabase/tests/walkover.test.sql`
- `test/pages/league/walkover_dialog_test.dart`
- `test/services/supabase/supabase_match_service_test.dart` (extended)

## Open questions

- Small points of a walkover: 25:0 per set (FIVB) is used. Alternative: leave walkovers out of the small-point ratio. Default: 25:0.

## Done when

- [x] `supabase test db` and `flutter test` green
- [x] Strings in both ARB files, `flutter gen-l10n` run
- [x] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR

## Backtrack

- Migration name: `20261231100400_walkover.sql` (the spec names `<ts>_walkover.sql`).
- Extra RPC `clear_walkover(p_match_id, p_reason)` and internal helper `tournament_clear_node_slot`: the S69 `correct_match_result` cannot return a match to SCHEDULED (it needs scores and a FINISHED match), so the "undo" of goal 3 is its own owner-only RPC with the same reason rules, the same bypass and the same log kind `corrected`; its update is the guarded one, so the S151 locks apply. For a knockout match it also empties the winner slot of the next node (and the third place node) and removes their not yet played matches (the lock guarantees no result and no start there). `correct_match_result` is replaced in the same migration (same signature) only to reset `walkover` to false. Operator decision D1 (2026-12-31, "Keep and add UI"): the owner gets a "Clear walkover" action (`MatchService.clearWalkover`, `ScheduleListController.clearWalkover`, `clear_walkover_dialog.dart`, an undo button on a FINISHED walkover row, owner only, with the required reason; l10n keys `walkoverClear*`, `walkoverCleared`). The match page has no action (the row is the entry).
- Extra check `matches_walkover_finished_check` (`not walkover or status = 'FINISHED'`): the flag cannot outlive the result.
- Column grants: `walkover` is NOT added to the client insert/update grants of `matches`, so only the RPCs and the service role write it.
- The log row of a walkover is `kind = 'entered'` with `source = 'walkover'` (the S70 trigger writes the row, the RPC tags it, like `approve_match_result`); a clear is `kind = 'corrected'` without a source.
- Error name for a FINISHED match is `match_finished` (the spec names only `match_started`); a winner who is not in the match is `invalid_winner` (22023). `mapWalkoverRpcError` maps `match_started` to the existing `ConflictKind.matchAlreadyStarted` (behaviour F8 decided by the generator: one kind and one text for one message; the spec's key `conflictMatchStarted` and the new `ConflictKind.matchStarted` are dropped, so the EN text reads "This match has already started.").
- l10n: `walkoverBadge` ("w.o." EN and PL) is defined by S153 (component track, not on this branch); S160 adds it with the S153 values, the key is shared with S153 and the merge keeps one copy. The other keys are the spec table (without `conflictMatchStarted`, dropped, see above). The dialog confirm button and heading reuse `walkoverAction`, Cancel reuses `commonCancel`, the success snackbar reuses `resultSaved`; the clear dialog reuses `correctResultReason` and `correctResultReasonRequired` for the reason field.
- "Existing schedule controller": the spec means `ScheduleListController` (it holds the `MatchService`; `ScheduleController` only generates schedules), which gets `recordWalkover`.
- The "match menu" of the spec: the app has no match menu, so the row gets a flag icon button (tooltip "Walkover") next to the referee button, shown to owner and admin for a scheduled match that has not started and has no pending referee result.
- Operator decision D3 ("Read rules first"): `showWalkoverDialog` reads `get_match_rules` through `MatchService.setsToWin` (`ScheduleListController.setsToWin`) before it opens; the text shows `sets_to_win:0` (2:0 in best of 3, 3:0 in best of 5). When the read fails, the text has no score (`walkoverBodyNoScore`); the database still writes the right score. The dialog takes no default `setsToWin` any more.
- The public match page is the same page as the match page (S43, `MatchCentre`), so one badge covers both; the public league page uses `MatchRow` read-only. The bracket node badge stays with S153/S155.
- Test file names: `test/services/supabase_match_service_walkover_test.dart` (the spec names `test/services/supabase/supabase_match_service_test.dart`, which does not exist; the match service tests live in `test/services/`), plus `test/pages/league/match_row_walkover_badge_test.dart`, `test/controllers/schedule_list_controller_walkover_test.dart` and `test/domain/standings/compute_standings_walkover_test.dart`. `test/controllers/schedule_list_controller_test.dart` got a stub for the new interface method; `test/services/supabase_match_service_test.dart` expects the `walkover` column in the select.
- The Dart standings test covers best of 5 (3:0): the Dart `matchPoints` and `isValidFinalScore` still know only best of 5 (the Dart side of S158 is not on this branch); best of 3 (2:0 gives 3 and 0 points) is checked in pgTAP.
- Extra files outside the spec list, each needed by the change: `lib/pages/league/schedule_tab.dart` (wires the walkover button and the refresh), `lib/domain/app_error.dart` and `lib/components/app_error_message.dart` (`ConflictKind.walkoverNextMatchAssigned`), `lib/services/error_mapper.dart` (`mapWalkoverRpcError`), `lib/controllers/schedule_list_controller.dart` (`recordWalkover`), `agent_docs/error-codes.md` (error table: `match_started`, `match_finished`, `invalid_winner`) and `test/services/supabase_match_detail_test.dart` (the select string now has `walkover`).
- Operator decision D6 ("Keep FINISHED, refuse"): known limit, clearing the walkover that finished a league leaves the league FINISHED while the match is SCHEDULED again (no status rollback exists). It applies to regular leagues too, not only to tournament finals (behaviour F6: a regular league could not hold a SCHEDULED match once FINISHED before S160); the state is recoverable, `canEnterResults` reads only `archivedAt`. Backlog: a rollback rule decided by the owner.
- `clear_walkover` is refused with `next_match_has_referee` (P0001, mapped to `Conflict(walkoverNextMatchAssigned)`) while the next knockout match or the third place match has a pending or confirmed referee (behaviour F4: the delete cascade would drop the assignment without the S106 cancellation mail). pgTAP row in `walkover.test.sql`; error table in `agent_docs/error-codes.md`.
- Review follow-up run (2026-12-31): the S160 migration, still uncommitted, was edited in place (the refusal above); `walkover.test.sql` gets rows for the helper grant (`tournament_clear_node_slot` not executable by anon or authenticated), both walkover log rows tagged, a 500-character reason and the referee refusal, and loses the unused helpers copied from S151; `ScheduleListController.isRecordingWalkover` is dropped (a private one-at-a-time flag, no notification); `walkover_dialog.dart` TestIds are per team; `ScheduleTab` has `_afterSave` for the shared refresh and tests for the walkover button rules (own file `test/pages/league/schedule_tab_walkover_test.dart`, so `schedule_tab_test.dart` stays under 500 lines); direct `mapWalkoverRpcError` tests. Not done: `WalkoverBadge` stays in `match_row.dart` (S153 may move it to `lib/components` when it reuses it), the `Match.fromJson` walkover test stays in `match_row_walkover_badge_test.dart`, and `schedule_tab.dart` is over the soft 400 line limit (about 440 lines, CI gate 500) because the callback plumbing of the two walkover entries goes through `_Content` and `_MatchSlivers` like the existing ones.
- The walkover log row is tagged by `... and l.source is null` in the subquery, so tagging stays deterministic when several FINISHED log rows of one match are written in one transaction.
