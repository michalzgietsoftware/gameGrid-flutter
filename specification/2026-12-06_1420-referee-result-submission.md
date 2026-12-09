# S65 Result submission by the assigned referee

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S65

**Depends on:** `2026-12-06_1410-match-referee-assignment-schema.md`, `2026-12-06_1145-volleyball-score-validation-domain.md`, `2026-12-06_1150-match-result-service.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. RPC `submit_match_result(match_id, home_score, away_score, set_scores)` (`security definer`) that allows an assigned referee (or owner/admin) to submit once, validating with the same rules as S34 on the server side (the existing `validate_set_scores` trigger plus final score check); referees get no direct UPDATE on `matches`.

## Goal

Let referees record results without being able to edit anything else.

## Non-goals

- No live scoring stream (Backlog).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- API-MATCH-PATCH, RULE-SETS, RULE-SCORE, Q-05 (decided: referee submission is write-once; correction is the owner-only action of S69).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_submit_match_result.sql` | create | RPC |
| `lib/services/supabase/supabase_match_service.dart` | change | `submitResult` uses RPC when the user is a referee |
| `supabase/tests/submit_match_result.test.sql` | create | pgTAP |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] Assigned referee can submit exactly once; second call returns a conflict.
- [ ] Non-assigned user is rejected; invalid set scores are rejected with the same messages as the trigger.
- [ ] Trigger updates league status as before.

## Tests to write

- `supabase/tests/submit_match_result.test.sql`: cases
- `test/services/match_service_referee_test.dart`: client mapping

## Open questions

- Should referee submissions need owner approval before counting in standings? Default: no.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Recorded during implementation (S86, slice A1b and A3, 2026-12-08 and 2026-12-09): the referee result write is the RPC `submit_match_result(p_match_id, p_home_score, p_away_score, p_set_scores)` (`20261208150000_referee_link_rpcs.sql`), write-once for the referee (a second call raises `match_finished`). It goes through the normal UPDATE path, so `validate_set_scores`, the league status trigger and `match_result_log` (referee as `changed_by`) run as for an owner entry. The owner may still correct a FINISHED result (decision 0002, logged as `overwritten`). The referee-side calls are documented in `docs/referee-app-contract.md`.
