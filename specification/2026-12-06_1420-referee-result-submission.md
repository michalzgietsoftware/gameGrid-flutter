# S65 Referee result proposal and approval in GameGrid

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S65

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

- [ ] A pending (unconfirmed), unassigned or revoked user calling `submit_match_result` gets `not_match_referee` and no row is written anywhere.
- [ ] The confirmed referee's valid submission creates one pending proposal, leaves the match unfinished, standings unchanged, and enqueues one email per owner/admin.
- [ ] Invalid sets are rejected with exactly the `validate_set_scores` messages.
- [ ] Approve: match FINISHED, standings and league status updated, `match_result_log` row with the approver; reject: no result, live lock released, owner can enter the result.
- [ ] A second submission raises `result_pending` (pending) or `match_finished` (approved).
- [ ] Owner/admin direct entry (S35) is unchanged and needs no approval.

## Tests to write

- `supabase/tests/referee_result_proposals.test.sql`
- `supabase/tests/referee_link_rpcs.test.sql` (update)

## Open questions

None. Decided 2026-12-09 (owner): the league owner or an admin approves; team managers are not asked.

## Backtrack

- 2026-12-09 (owner requirement D): the original scope (write-once `submit_match_result`) shipped early in S86. This spec now turns the submission into a proposal that a league owner/admin approves; the earlier open question "Should referee submissions need owner approval before counting in standings? Default: no." is answered yes by the owner.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db`, Deno tests green
- [ ] No new user-facing strings in the app
- [ ] `supabase/CLAUDE.md` updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
