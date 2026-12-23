# S65 Referee result proposal and approval in GameGrid

**Status:** Done | **Release:** v0.9.0 Referee integration | **ID:** S65

**Depends on:** `2026-12-06_1410-match-referee-assignment-schema.md`, `2026-12-06_1145-volleyball-score-validation-domain.md`, `2026-12-06_1150-match-result-service.md`, `2026-12-06_1335a-one-time-result-entry-and-owner-correction.md`, `2026-12-06_1350a-email-outbox-queue.md`

## TLDR

Backend. Rescoped 2026-12-09 (owner requirement D). S86 already ships `submit_match_result`, which today finishes the match at once. New rule: a result from VolleyRef is accepted only from the CONFIRMED referee assigned to that match (S63); anyone else gets `not_match_referee` and nothing is stored. An accepted submission is a PROPOSAL: it is stored in `match_result_proposals`, the match stays unfinished, and a league owner/admin approves it in GameGrid (S107) before it counts. Approval writes the result through the normal path (FINISHED, standings, league status, `match_result_log`); rejection lets the owner enter the result manually. The owner is told by email (S104).

## Goal

Results from the referee app fill the score automatically but never reach standings without a GameGrid approval.

## Non-goals

- No UI (S107). No change to direct result entry by owner/admin (S35, S36, S69): no approval for them.
- No statistics (S110).

## Legacy behaviour reference

API-MATCH-PATCH, RULE-SETS, RULE-SCORE, Q-05 / decision 0002 (one-time entry; owner correction is S69).

## Design notes

```
match_result_proposals(
  match_id uuid pk references matches(id) on delete cascade,     -- one open or decided proposal per match
  home_score smallint not null, away_score smallint not null, set_scores jsonb not null,
  submitted_by uuid not null references auth.users(id),
  submitted_at timestamptz not null default now(),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  decided_by uuid null references auth.users(id) on delete set null,
  decided_at timestamptz null,
  reject_reason text null check (reject_reason is null or char_length(reject_reason) <= 500)
)
```

- `submit_match_result` (same signature, new body): requires `is_match_referee` (confirmed, S63) and a started, live match; validates with the same rules as `validate_set_scores` (a validation function shared with the trigger, so the messages are identical) WITHOUT writing `matches`; inserts the proposal (`pending`); freezes the live row (`match_live.final = true`; `push_match_live` then raises `result_pending`); enqueues `result_awaiting_approval` to the league owner and admins. Returns `{"status":"pending_approval"}` instead of `void`. A second call while pending raises `result_pending`; after approval `match_finished`.
- `approve_match_result(p_match_id uuid)` (owner/admin): writes `home_score`, `away_score`, `set_scores`, `status = 'FINISHED'` under the `app.referee_rpc` bypass, so the existing triggers update standings, league status and `match_result_log` (`changed_by` = approver; the log row notes `source = 'referee_proposal'` and the referee id); deletes `match_live`; proposal `approved`.
- `reject_match_result(p_match_id uuid, p_reason text)` (owner/admin): proposal `rejected`, deletes `match_live`, so the live lock ends and the owner can enter the result through S36 (the match keeps `started_at`). The referee may not resubmit (S69 one-time rule); a later fix is the owner's.
- `guard_live_match`: "live" now means started, not FINISHED and no decided proposal; while a proposal is pending the owner still cannot write `matches` directly (approve or reject first).
- `set_match_stats_status`: the 24-hour window starts at `submitted_at` of the proposal, not at FINISHED (S110 widens the callers to statisticians).
- Contract changes are collected in S111 (the contract document is updated there, not here).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_referee_result_proposals.sql` | create | table (RLS: select for owner/admin and the submitting referee), new RPC bodies, guard change, shared validation function |
| `supabase/functions/email-worker/templates/result_awaiting_approval.ts` | create | EN/PL |
| `supabase/tests/referee_result_proposals.test.sql` | create | pgTAP |
| `supabase/tests/referee_link_rpcs.test.sql` | change | submit no longer finishes the match |
| `supabase/CLAUDE.md` | change | file map, invariants |

## Service API

None in this spec (S107).

## Controller API

None in this spec.

## l10n keys

None (no UI; the email template is EN/PL).

## Acceptance criteria

- [x] A pending (unconfirmed), unassigned or revoked user calling `submit_match_result` gets `not_match_referee` and no row is written anywhere.
- [x] The confirmed referee's valid submission creates one pending proposal, leaves the match unfinished, standings unchanged, and enqueues one email per owner/admin.
- [x] Invalid sets are rejected with exactly the `validate_set_scores` messages.
- [x] Approve: match FINISHED, standings and league status updated, `match_result_log` row with the approver; reject: no result, live lock released, owner can enter the result.
- [x] A second submission raises `result_pending` (pending) or `match_finished` (approved).
- [x] Owner/admin direct entry (S35) is unchanged and needs no approval.

## Tests to write

- `supabase/tests/referee_result_proposals.test.sql`
- `supabase/tests/referee_link_rpcs.test.sql` (update)

## Open questions

None. Decided 2026-12-09 (owner): the league owner or an admin approves; team managers are not asked.

## Backtrack

- 2026-12-09 (owner requirement D): the original scope (write-once `submit_match_result`) shipped early in S86. This spec now turns the submission into a proposal that a league owner/admin approves; the earlier open question "Should referee submissions need owner approval before counting in standings? Default: no." is answered yes by the owner.

- S65 implementation (iteration 1, migration `20261222140000_referee_result_proposals.sql`):
  - `submit_match_result` returns `jsonb` (`{"status":"pending_approval"}`), not `json`, to match the other S63 RPCs. The return type changes, so the function is dropped and created again; its grants are restated.
  - No `match_live.final` column. The proposal row is the freeze: `push_match_live` refuses with `result_pending` (pending) or `result_rejected` (rejected) while a proposal exists, which also covers the rejected case where `match_live` is already gone.
  - `match_result_proposals.submitted_by` is nullable with `on delete set null` (spec: not null). A `not null` with a plain foreign key would block deleting a referee account that has a pending proposal, which the existing account-deletion tests and the CLAUDE.md rule forbid.
  - `match_result_log` gets two columns, `source` (check: `referee_proposal`) and `referee_user_id` (on delete set null), because the log had no place for the referee. `approve_match_result` tags the row it just wrote with an update after the write, not through a transaction setting: a client that sets its own setting could otherwise label its direct write as a proposal.
  - `validate_set_scores()` keeps its name and messages; its rules move to `check_set_scores(jsonb, smallint, smallint)` (internal, no client execute), and the trigger function becomes `security definer` so that the invoking client needs no execute on the helper.
  - Extra refusals not in the spec: a second submit after a rejection raises `result_rejected` (the spec names only `result_pending` and `match_finished`); `abort_live_match` raises `result_pending` while a proposal is pending (otherwise the owner could approve a result for a match whose start was undone); `reject_match_result` raises `invalid_reject_reason` above 500 characters.
  - The approval and rejection refusals reuse the S56 wording: `not_league_admin` (42501) for a caller that is neither owner nor admin, `result_not_pending` (P0001) when the proposal is not pending.
  - `set_match_stats_status` (iteration 2, orchestrator decision): the 24-hour window starts at `submitted_at` of the match's proposal when one is pending or approved (the spec's rule, widened to a pending proposal, which is the referee's own submission); without one (an owner entry, or a rejected proposal) it starts at the finish from `match_result_log`, as in S63. A started, unfinished match stays open as before. Consequence: a proposal approved more than 24 hours after its submission gives no window after the approval; the flag stays open while the proposal is pending.
  - `submit_match_result` (iteration 2): the proposal-status check (`result_pending`, `result_rejected`, `match_finished`) runs before `check_set_scores`, so a repeat submit with an invalid payload gets the status error, not the validation message.
  - Contract change deferred to S111: `docs/referee-app-contract.md` is not edited here (`submit_match_result` now returns pending_approval and the new RPCs `approve_match_result` and `reject_match_result` are not in the contract yet).
  - Extra files changed (allowed extras): `supabase/tests/referee_link_rpcs.test.sql` (submit leaves the match SCHEDULED until the owner approves; plan 135; the log assertion now names the owner as changed_by and the referee as source), `supabase/tests/one_time_result_entry.test.sql` (second submit is `result_pending`; owner approval added before the owner's direct-update check; plan 90), `agent_docs/referee-app-handoff.md` (approve or reject steps and the new refusal texts in the curl flow), `supabase/CLAUDE.md` (migration map, tests list, S65 invariant).
  - No change needed: the `result_awaiting_approval` template, its registry entry, its CHECK value and its index.test.ts case were already in place (S104 and S106). The app has no wrapper for `submit_match_result` (`lib/services/match_live_service.dart` says VolleyRef calls it), so no Dart file changed (no UI in this spec).

## Done when

- [x] Acceptance criteria above all checked
- [x] `supabase db reset`, `supabase db lint`, `supabase test db`, Deno tests green
- [x] No new user-facing strings in the app
- [x] `supabase/CLAUDE.md` updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
