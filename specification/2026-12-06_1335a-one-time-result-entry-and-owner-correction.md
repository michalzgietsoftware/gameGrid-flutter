# S69 One-time result entry and owner-only correction

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S69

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

- [ ] Second `submitResult` on a FINISHED match fails in the database, even with a hand-crafted PostgREST call.
- [ ] Only the league owner can call `correct_match_result`; admin, viewer, referee and anon get a permission error.
- [ ] Every correction writes a log row with `changed_by`, `changed_at`, old and new values and the reason.
- [ ] The correction dialog is not in the widget tree for non-owners.

## Tests to write

- `supabase/tests/one_time_result_entry.test.sql`
- `test/services/match_service_correct_test.dart`
- `test/pages/league/correct_result_dialog_test.dart`

## Open questions

None. Decided 2026-12-06.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
