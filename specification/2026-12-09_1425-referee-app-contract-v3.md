# S111 VolleyRef contract update for assignments, approval and statistics

**Status:** Done | **Release:** v0.9.0 Referee integration | **ID:** S111

**Depends on:** `2026-12-06_1425-referee-app-integration-contract.md`, `2026-12-06_1410-match-referee-assignment-schema.md`, `2026-12-06_1422-my-assigned-matches-rpc.md`, `2026-12-09_1420-match-statistics-and-volleyref-access.md`

## TLDR

Docs + contract tests. The owner requirements of 2026-12-09 (C, D, E) change what VolleyRef sees. This spec is the one place that edits `docs/referee-app-contract.md` (the SQL still wins): it adds a changelog entry and documents the new rules, RPCs and error texts, and extends the shared test vectors. The QR v2 link format does not change.

## Goal

VolleyRef can implement the new behaviour from the contract alone.

## Non-goals

- No SQL (S63, S65, S75, S110 own it). No VolleyRef code.

## Legacy behaviour reference

S86 contract, decision 0015.

## Contract changes (to write into `docs/referee-app-contract.md`)

| Area | Before (S86) | After |
|---|---|---|
| Who may referee | the user who claimed the QR | a CONFIRMED referee: QR claim (confirmed at once) or owner assignment confirmed by the referee (S63) |
| New RPCs for VolleyRef | none | `respond_match_referee(p_match_id, p_accept)`; `set_referee_capability(p_on)`; `my_match_access(p_match_id)`; `submit_match_statistics(...)`; `get_match_statistics(p_match_id, p_team_id)`; `my_statistician_matches()` |
| `my_assigned_matches()` (S75) | not implemented | lists pending and confirmed assignments with `referee_status` |
| `start_match`, `push_match_live`, `submit_match_result` | assigned referee | confirmed referee; a pending referee gets `not_match_referee` |
| `submit_match_result` result | `void`, match FINISHED at once | `{"status":"pending_approval"}`; match stays unfinished until a GameGrid owner/admin approves (S65); new error `result_pending`; push after submit raises `result_pending` |
| Live row after submit | deleted | kept, frozen (`final = true`), until approval or rejection |
| `set_match_stats_status` callers | assigned referee | confirmed referee or statistician of either team; 24-hour window starts at submission |
| Statistics content | GameGrid never receives it | accepted from statisticians only, versioned envelope, max 256 KB (S110) |
| Statistics read access | n/a | `get_match_statistics` returns data only to the team's statisticians, all managers of the team (owner and manager roles, implicit) and users on the team's access list (S110, S112); `my_match_access.can_view_stats_team_ids` tells VolleyRef which team statistics the user may open |
| Tabs in VolleyRef | not specified | "Match" and "Statistics" open only when `my_match_access` returns `can_referee` or `can_record_stats`; statistics writes need `can_record_stats`, live and result writes need `can_referee` |
| Claim errors | as S86 | new `{"error":"referee_role_required"}` (returned, not raised; no attempt counted; token stays valid) when the caller has no referee role; VolleyRef offers the user's own declaration through `set_referee_capability(true)` and retries. Claiming never grants the role. |

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `docs/referee-app-contract.md` | change | sections 3 (RPC table), 3.4, 3.5, new sections for assignments, access and statistics, changelog |
| `test/contract/referee_rpc_errors_vectors.json` | create | error texts per RPC, shared with VolleyRef |
| `test/contract/referee_rpc_errors_test.dart` | create | checks the JSON against a list kept next to the migrations (`supabase/tests` grep helper) |
| `agent_docs/referee-app-handoff.md` | change | local test steps for assignment confirmation and approval |

## Service API

None.

## Controller API

None.

## l10n keys

None.

## Acceptance criteria

- [x] Every row of the table above is in the contract with argument names, return shapes and error texts equal to the merged SQL.
- [x] The changelog names the GameGrid version that ships the change.
- [x] The QR v2 vectors are unchanged and their test still passes.

## Tests to write

- `test/contract/referee_rpc_errors_test.dart`

## Open questions

None.

## Backtrack

2026-12-23 (implementation, iteration 1). Where the table above and the merged SQL differ, the contract and the test vectors follow the SQL:

1. **Live row after submit.** The table says "kept, frozen (`final = true`)". There is no `final` column (S65). The proposal row freezes the match: `push_match_live` raises `result_pending` or `result_rejected`. `submit_match_result` keeps `match_live`; `approve_match_result` and `reject_match_result` delete it. Contract 3.4 and 4.
2. **`submit_match_result` errors.** Besides `result_pending` and `match_finished`, the SQL raises `result_rejected` for a resubmission after a rejection. The proposal status is checked before the payload. The set-rule messages come from `check_set_scores` (the same function the `matches` trigger uses), not from `validate_set_scores` directly. Contract 3.4, 7.
3. **`set_match_stats_status` window.** The table's "24-hour window starts at submission" is the S65 rule: a started, unfinished match is open (also while a proposal is pending or after a rejection). After FINISHED the window runs 24 hours from the approved or pending proposal's `submitted_at`, or from the finish when there is no proposal. Contract 3.5, 3.8.
4. **`set_match_stats_status` callers and error.** Callers are the confirmed referee or a statistician of either team (S110). Non-participants get `not_match_participant` (42501), not `not_match_referee` (S110 Backtrack). Contract table, 3.5.
5. **Arguments and shapes not given in the table.** `submit_match_statistics(p_match_id, p_team_id, p_format_version smallint, p_rev integer, p_payload jsonb)` returns the stored row; `get_match_statistics` returns the row or `null` and raises `not_authorised_for_statistics`; `my_match_access` returns `{can_referee, can_record_stats, referee_status, can_view_stats_team_ids}` (`referee_status` is an extra key); `my_statistician_matches` returns the columns of the SQL; `my_assigned_matches` returns `match_id, league_id, league_name, home_team, away_team, scheduled_at, status, referee_status`. Contract 3.6 to 3.8.
6. **Statistics envelope.** The payload limit is `pg_column_size(payload) <= 262144` bytes (256 KB), `format_version` 1 to 100, `rev` 0 to 1000000. A stale `rev` changes nothing and returns the stored row (S110). Contract 3.8.
7. **Rows added to the table.** `respond_match_referee`, `set_referee_capability`, `my_referee_assignments` (S106, not in the spec), `assign_match_referee` and `unassign_match_referee` (owner, GameGrid only), `approve_match_result` and `reject_match_result` (S65, GameGrid only; `reject_match_result` takes `p_reason` up to 500 characters, else `invalid_reject_reason`). The statistics access grants (`grant_statistics_access`, `revoke_statistics_access`, `list_statistics_access`) are GameGrid only (S112) and are named in one sentence, not in the table. Contract 3.
8. **`respond_match_referee` and `set_referee_capability` errors.** Null booleans raise `invalid_argument` (S63 Backtrack; not in the table). `respond_match_referee` also raises `match_already_started` and `assignment_not_pending`; it returns the assignment row. `set_referee_capability` returns nothing. Contract 3.6.
9. **`claim_match_referee`.** `referee_role_required` is returned before the match lookup and before any attempt is recorded. A successful claim makes the caller `confirmed` at once (S63). Contract 3.1.
10. **`abort_live_match` and `create_referee_invite`.** The caller is the owner or an admin (S56, `has_league_role`); the text `not_league_owner` is kept. `abort_live_match` also raises `result_pending` while a proposal is pending (S65). Contract table.
11. **Contract scope beyond the table.** Section 7 (error handling) gained rows for the new texts, section 8 says the v0.9.0 changes are not a new payload version, section 9 says that statistics content is not in the contract, and section 10 is the changelog that names GameGrid v0.9.0. The QR v2 format, `test/contract/referee_link_v2_vectors.json` and its test are unchanged.
12. **Statistics tabs.** The table's tab rule ("Match" and "Statistics" open for `can_referee` or `can_record_stats`) is written as stated. A user who only has a statistics grant (`can_view_stats_team_ids` not empty, no role) therefore has no tab under this rule. Left open for the owner; the contract does not invent a rule.
13. **Shared error vectors.** `test/contract/referee_rpc_errors_vectors.json` lists every RPC error of contract sections 3 and 7 by RPC. `test/contract/referee_rpc_errors_test.dart` checks each text and SQLSTATE against the latest definition of its RPC in `supabase/migrations` (the SQL that runs), with the helper `check_set_scores` for the set-rule messages.
14. **Display of a rejected proposal (follow-up, not changed in S111).** After a rejection the match is SCHEDULED with `started_at` set and no `match_live` row; the client lock does not apply (`guard_live_match`). GameGrid's `matchDisplayStatus` (`lib/domain/match_display_status.dart`) still derives `live` from `started_at` alone, so such a match shows as live. Orchestrator decision: the display file is not changed here. Follow-up: derive live from the lock rule or from the `match_live` row. Contract section 6 notes the state.

Recorded after close (2026-12-23, docs only): client guidance added to `docs/referee-app-contract.md` sections 2, 3.1, 3.3, 3.4, 4, 7 and 10 (error mapping by `message`, `PGRST301` refresh, push `rev` and `serving`, best-effort final push, restart recovery, repeat claim on a finished or aborted match), each checked against the migrations, after the VolleyRef claim spec review requested through the S134 session; one checklist line in `docs/referee-integration-guide.md` section 5 (section 1a untouched). Corrected from the review: the live row is kept while a proposal is pending (not deleted on submit), a push then raises `result_pending`, and `match_live_select_assigned` uses `is_match_referee_any` (pending or confirmed).

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter test` green
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
