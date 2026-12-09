# S111 VolleyRef contract update for assignments, approval and statistics

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S111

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

- [ ] Every row of the table above is in the contract with argument names, return shapes and error texts equal to the merged SQL.
- [ ] The changelog names the GameGrid version that ships the change.
- [ ] The QR v2 vectors are unchanged and their test still passes.

## Tests to write

- `test/contract/referee_rpc_errors_test.dart`

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter test` green
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
