# S35 Match result submission service

**Status:** Done | **Release:** v0.5.0 Results & Standings | **ID:** S35

**Depends on:** `2026-12-06_1140-match-model-and-schedule-list.md`, `2026-12-06_1145-volleyball-score-validation-domain.md`, `2026-12-06_1147-match-result-audit-log.md`, `2026-12-06_1146-lifecycle-trigger-edge-cases.md`

## TLDR

`MatchService.submitResult(leagueId, matchId, ResultInput)`: validates with the domain (S34), updates the match (`status = FINISHED`, scores, `set_scores` when provided), and returns the updated `Match`. The DB trigger then recalculates the league status.

## Goal

Equivalent of `PATCH /api/leagues/:id/matches/:match_id` for the owner.

## Non-goals

- No UI.
- No referee path (S65).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- API-MATCH-PATCH, RULE-LIFECYCLE (trigger effect), Q-05, `reference-code/services/matches.service.ts#updateMatchResult`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/services/match_service.dart` | change | add `submitResult` |
| `lib/services/supabase/supabase_match_service.dart` | change | update with `.eq('id').eq('league_id')` (verifies the match belongs to the league) |
| `lib/models/result_input.dart` | create | `ResultInput {int homeScore, awayScore, SetScores? setScores}` |
| `lib/domain/result_policy.dart` | create | `const bool kAllowResultOverwrite = true;` (single place; S69 flips it to `false` in v0.8.0) |

## Service API

```dart
Future<Result<Match>> submitResult(String leagueId, String matchId, ResultInput input, {bool allowOverwrite = kAllowResultOverwrite});
```

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Design notes

**Decision (2026-12-06, owner), Q-05 option b in two steps:**

1. Now (v0.5.0): parity with `allowOverwrite = true` behind one constant, and every overwrite recorded. Fact check: the existing audit trigger `handle_audit_fields` covers only `profiles` and `leagues`; `matches` has no audit columns, so S70 adds a small audit trigger and log table for result changes.
2. v0.8.0 (roles): one-time entry by the assigned referee or the owner, plus an owner-only "correct result" action that records who and when (S69). S65 (referee submission) is write-once from the start.

Record: `docs/decisions/0002-results-overwrite-policy.md`.

## Acceptance criteria

- [x] Input validation: `isValidFinalScore`, and when sets are present `validateMatch` plus `homeWins == homeScore && awayWins == awayScore`; failures -> `Validation` (never reaches the DB).
- [x] Payload: `home_score`, `away_score`, `status: 'FINISHED'`, and `set_scores` only when provided (same as old: omitting keeps the previous value).
- [x] Zero rows updated -> `NotFound`; DB trigger exception -> `Conflict(businessRuleViolation)` via the error mapper.
- [x] Policy flag `allowOverwrite` (default `kAllowResultOverwrite = true` = old behaviour, decision 2026-12-06) decides whether an already FINISHED match may be updated; when `false` returns `Conflict(resultAlreadySubmitted)`.
- [x] Every overwrite of a FINISHED match is recorded by the audit trigger of S70 (who, when, old and new scores); the service test documents that the client does not write the log itself.

## Tests to write

- `test/services/supabase_match_service_submit_test.dart`: payload, validation short-circuit, not found, trigger error
- `test/services/match_result_policy_test.dart`: allowOverwrite true/false; default equals `kAllowResultOverwrite`

## Backtrack

Recorded during implementation (`lib/services/supabase/supabase_match_service.dart`, `lib/domain/result_policy.dart`, `lib/models/result_input.dart`):

- Localisation: the spec says "None new". The owner-visible message for the new kind needs its own text, so two keys were added in both ARB files: `conflictResultAlreadySubmitted` (EN and PL), mapped in `lib/components/app_error_message.dart` and covered in `test/components/app_error_message_test.dart`.
- `ConflictKind.resultAlreadySubmitted` added to `lib/domain/app_error.dart`. `agent_docs/error-codes.md` has a new section for the result rules, and the ConflictKind count there is now thirteen.
- The S34 checks run inside `SupabaseMatchService.submitResult` (private `_validateResult`), as the spec's file table implies; they are not a separate domain file. Field keys of the `Validation`: `homeScore` and `awayScore` (`invalidFinalScore` or `setsMismatch`), `setN` for a set error (the `SetErrorCode` name) and `setScores` for a form error (the `MatchFormError` name). The values are machine codes, not user text.
- Zero rows is detected from the returned rows (`select` after `update`), not from `.single()`: a `PGRST116` would reach the same `NotFound`, but the explicit check keeps the embedded teams in the same request.
- The overwrite guard reads the status and then updates in a second request. The two are not atomic: a concurrent result entry between them can still overwrite a FINISHED match. Acceptable while `kAllowResultOverwrite` is true; S69 must make the guard atomic (update with a status filter) when the flag becomes `false`.
- Test-side: `test/fakes/fake_match_service.dart` records `submitResult` (leagueId, matchId, input, allowOverwrite) and takes a configurable `submitResultResult`; `test/controllers/schedule_list_controller_test.dart` has a second `MatchService` implementation that throws `UnimplementedError` for `submitResult`.
- `lib/models/result_input.dart` has no `fromJson`/`toJson`: it is only an input value, never read from or stored as JSON by the client.

## Open questions

None. Resolved 2026-12-06 (see Design notes). Follow-up in v0.8.0: S69.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One PR for this spec only
