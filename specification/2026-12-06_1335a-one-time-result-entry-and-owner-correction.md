# S69 One-time result entry and owner-only correction

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S69

**Depends on:** `2026-12-06_1335-rls-policies-rewrite.md`, `2026-12-06_1150-match-result-service.md`, `2026-12-06_1147-match-result-audit-log.md`

## TLDR

Second step of decision Q-05: results become one-time entries (by the owner/admin now, by the assigned referee in S65) and the only way to change a FINISHED result is the owner-only action "Correct result", which records who and when (S70 log, kind `corrected`, with a reason). Flips `kAllowResultOverwrite` to `false` and enforces it in the database, not only in the client.

## Goal

No silent or accidental result changes once roles exist; corrections are explicit and traceable.

## Non-goals

- No referee submission RPC (S65).
- No UI to browse the log.
- Admins cannot correct (owner only), by decision.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- API-MATCH-PATCH, Q-05, RULE-LIFECYCLE.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_one_time_result_entry.sql` | create | RLS/trigger: result columns of a FINISHED match cannot be updated directly; RPC `correct_match_result(p_match_id, p_home, p_away, p_set_scores, p_reason)` SECURITY DEFINER, pinned `search_path`, owner check via `has_league_role(league_id, '{owner}')`, writes S70 log row of kind `corrected` |
| `supabase/tests/one_time_result_entry.test.sql` | create | pgTAP matrix: owner, admin, viewer, referee, anon |
| `lib/domain/result_policy.dart` | change | `kAllowResultOverwrite = false` |
| `lib/services/match_service.dart` | change | `correctResult(...)`; `submitResult` returns `Conflict(resultAlreadySubmitted)` for FINISHED |
| `lib/pages/league/correct_result_dialog.dart` | create | owner-only dialog with reason field, reusing the set-by-set form (S36) |
| `test/services/match_service_correct_test.dart` | create | tests |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `correctResultAction` | Correct result | Popraw wynik |
| `correctResultReason` | Reason for the correction | Powód korekty |
| `conflictResultAlreadySubmitted` | A result was already entered. Only the owner can correct it. | Wynik został już wprowadzony. Poprawić go może tylko właściciel. |

## Acceptance criteria

- [x] Second `submitResult` on a FINISHED match fails in the database, even with a hand-crafted PostgREST call.
- [x] Only the league owner can call `correct_match_result`; admin, viewer, referee and anon get a permission error.
- [x] Every correction writes a log row with `changed_by`, `changed_at`, old and new values and the reason.
- [x] The correction dialog is not in the widget tree for non-owners.

## Tests to write

- `supabase/tests/one_time_result_entry.test.sql`
- `test/services/match_service_correct_test.dart`
- `test/pages/league/correct_result_dialog_test.dart`

## Open questions

None. Decided 2026-12-06.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One PR for this spec only

## Backtrack

Recorded during implementation (migration `20261214150000_one_time_result_entry.sql`, Dart `lib/services/supabase/supabase_match_service.dart`, `lib/pages/league/correct_result_dialog.dart`):

- Migration, log table (S70 extended, not edited): `match_result_log` gets a `reason` column and kind `corrected`. The check constraint `match_result_log_kind_check` is replaced; `match_result_log_reason_check` requires a non-blank reason for `corrected`. The S70 trigger function `log_match_result_change` is re-created (same trigger) to write `corrected` rows with the reason from the transaction setting `app.result_correction_reason`.
- Guard scope: trigger `trigger_guard_finished_result` (BEFORE UPDATE) also guards `status` of a FINISHED match, not only the three scores and `set_scores`. Without it a FINISHED match could be set back to SCHEDULED by a direct update. Schedule columns, team ids and the referee live columns are not guarded.
- Error codes: a refused direct change raises P0001 `result_already_submitted` (not 42501), so a generic RLS `permission denied` does not hide it. Dart maps the message to `Conflict(resultAlreadySubmitted)` before the generic P0001 mapping.
- Correction RPC: also refuses a match that is not FINISHED (`match_not_finished`, P0001), an unchanged result (`correction_no_change`, P0001), a reason longer than 500 characters (`reason_too_long`, 22023), a null score or set list (`invalid_result`, 22023). A non-existing match is `not_league_owner` (42501), so the RPC does not reveal whether a match id exists. Anon gets 42501 from the missing EXECUTE grant.
- Existing tests changed because they encoded the old overwrite rule (all in the same commit): `supabase/tests/match_result_log.test.sql` (plan 25 to 26; a direct overwrite is now refused, the correction goes through `correct_match_result` and is logged as `corrected` with its reason); `supabase/tests/referee_link_rpcs.test.sql` (plan 130 to 131; the owner's direct correction of a FINISHED referee match is refused and the same correction goes through the RPC; the owner reopen of a FINISHED referee match and of a FINISHED never-started match is refused with `result_already_submitted`, because the S69 guard runs before the S86 live lock, so the expected code of that cell changed from `match_is_live`).
- Dart: `submitResult` no longer pre-reads the status. The pre-read left a race (S35 Backtrack); the database statement is now the only guard. As a consequence `allowOverwrite` no longer changes the outcome (true and false both give `Conflict(resultAlreadySubmitted)` for a FINISHED match). `kAllowResultOverwrite` is `false`. Tests: `test/services/match_result_policy_test.dart` rewritten to match (no GET request any more).
- Owner check in the UI: the league page loads the league with `getMine` (filter on `user_id`), so `League.myRole` is not populated there. The correction is offered when `league.userId == session.user.id` (the owner rule of `LeagueRules.canCorrectResultAsRole` with `LeagueRole.owner`); the database check stays the authority.
- Reason validation: the client returns `Validation({'reason': 'required'})` or `'tooLong'` and `Validation({'setScores': 'required'})` without a request; no new l10n key was needed for them (the dialog uses `correctResultReasonRequired` for the blank case).
- Success snackbar of the correction reuses `resultSaved` (no separate key).
- l10n: `conflictResultAlreadySubmitted` text changed to the spec text (EN and PL) from the S35 wording. New keys `correctResultAction`, `correctResultReason`, `correctResultReasonRequired` (EN and PL; the EN descriptions are in `app_en.arb`).
- Not fixed (found on the way, out of scope): `LeagueRules.canEnterResults(league)` used by the league page ignores the role (an admin or a viewer route would get entry); the league page is owner-only today through `getMine`. The schedule row for a FINISHED match shows no result button to an admin (the row has no tap).
- Review note (residual paths, known and out of scope): the guard covers `status`, `home_score`, `away_score` and `set_scores` of a FINISHED match. Two other ways to change standings remain for owner and admin because `matches_delete`, `matches_insert` and `matches_update` do not guard them: (1) deleting a FINISHED match and inserting a new one (the delete cascades the `match_result_log` rows, so the trail disappears; `one_time_result_entry.test.sql` pins the delete as allowed on purpose), (2) swapping `home_team_id` and `away_team_id` with a plain UPDATE (not logged). The spec text only protects the result columns. A follow-up spec should restrict the delete of a FINISHED match to the owner (or forbid it) and guard the team ids of a FINISHED match.
