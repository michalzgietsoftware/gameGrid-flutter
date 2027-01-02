# S158 Match rules: schema, validation and the VolleyRef contract

**Status:** Done | **Release:** v0.10.0 Teams & managers | **ID:** S158

**Depends on:** `2026-12-06_1335a-one-time-result-entry-and-owner-correction.md`, `2026-12-06_1420-referee-result-submission.md`, `2026-12-08_0950-referee-app-link-contract.md`, `2026-12-09_1425-referee-app-contract-v3.md`, `2026-12-29_1125-tournament-schema-and-rls.md`

## TLDR

Owner decision 2026-12-29 (S145 Q1): matches can be played to two won sets, and VolleyRef must learn the rules of a match when it claims it: sets to win, timeout length (30 or 60 s), substitutions per set (6 or 8), and more keys later. GameGrid stores an extensible `match_rules` object per league with an optional override per tournament stage, freezes the effective rules on the match at `start_match`, checks results against them, and sends them to VolleyRef in the claim header, in `my_assigned_matches` and through a new `get_match_rules` RPC. The QR stays v2. Agreed with the VolleyRef session (refereeapp-46) on 2026-12-29.

## Goal

1. Rules object, `format_version` 1 (snake_case keys, agreed with VolleyRef):

   | Key | Allowed in v1 | Default | Checked by the server |
   |---|---|---|---|
   | `format_version` | 1 | 1 | yes |
   | `sets_to_win` | 2, 3 | 3 | yes (results, live ranges) |
   | `set_points` | 25 | 25 | yes |
   | `deciding_set_points` | 15 | 15 | yes |
   | `min_lead` | 2 | 2 | yes |
   | `timeouts_per_set` | 2 | 2 | no (VolleyRef only) |
   | `timeout_seconds` | 30, 60 | 30 | no |
   | `substitutions_per_set` | 6, 8 | 8 | no (soft limit in VolleyRef) |
   | `technical_timeouts` | false | false | no |

   Plain JSON in the RPC responses (owner decision 2026-12-29): nothing is encoded or signed, and nothing goes into the QR. **Tolerant reader on both sides:** each app declares in code the keys it reads and what it reads from them. An unknown key is ignored and kept (GameGrid stores and passes it through unchanged), and an absent key takes the default. A known key that is present with the wrong JSON type or `null` (`"sets_to_win": "2"`, `"sets_to_win": null`, `true` for a number) is an unsupported value, never "missing": reading it as the default could make VolleyRef play best of 5 while GameGrid froze best of 3. A JSON number with an integral value is read as that integer (`2.0` is `2`); a fraction (`2.5`) is unsupported. `rules` itself `null`, absent or not an object means the defaults, the same as `{}`. GameGrid always writes known keys as integers or booleans (`valid_match_rules` normalises `2.0` to `2` and refuses the rest with `invalid_match_rules`). `valid_match_rules(jsonb)` checks only the keys GameGrid knows, against the table above. A new key needs no change in the other app until that app starts reading it. VolleyRef adds one rule for the keys it reads: a value it cannot play makes it refuse to start ("update the app") instead of playing other rules. A key that changes scoring and must be safe to ignore for old apps needs a new MAJOR `format_version`.
2. Storage: `leagues.match_rules jsonb not null default '{"format_version":1}'`, `league_stages.match_rules jsonb null` (override for that stage), `matches.match_rules jsonb null` (snapshot written by `start_match`, and by the owner's result entry when no snapshot exists). `effective_match_rules(p_match_id)` returns the snapshot, else the stage override, else the league rules, with the defaults filled in. Rules of a league or stage can change only while no match in that scope has started or finished (`match_rules_locked`).
3. Validation follows the effective rules: `check_set_scores` gets a rules argument (winner has `sets_to_win` sets, `2 * sets_to_win - 1` sets at most, deciding set to `deciding_set_points`); the `validate_set_scores` trigger, `submit_match_result` and the owner result paths pass the match's rules; `push_match_live` ranges become `current_set` 1..`2 * sets_to_win - 1` and sets 0..`sets_to_win`.
4. Points: best of 3 uses the same table pattern: 2:0 gives 3:0, 2:1 gives 2:1 (best of 5 unchanged: 3:0 and 3:1 give 3:0, 3:2 gives 2:1). `league_standings` and the S157 ranking use it.
5. Contract (`docs/referee-app-contract.md`, additive inside v2, changelog entry): `rules` in the `claim_match_referee` success header (also on the idempotent repeat claim) and in each `my_assigned_matches` row; `get_match_rules(p_match_id)` for the confirmed referee, the owner and admins (`not_match_referee` otherwise). Client rule stated in the contract: an unknown key is ignored, a missing key takes the default, a known key with a value the app cannot play, or a higher MAJOR `format_version`, makes the app refuse to start with "update the app". The referee cannot change the rules in VolleyRef; substitutions and timeouts are never sent to or checked by GameGrid.
6. Shared vectors `test/contract/match_rules_v1_vectors.json`: missing `rules`, `"rules": null`, `rules` not an object (array, string), empty object, `"sets_to_win": "2"` (unsupported), `"sets_to_win": null` (unsupported), `"sets_to_win": 2.0` (accepted as 2), `"sets_to_win": 2.5` (unsupported), `"technical_timeouts": 0` (unsupported), best of 5 default, best of 3 with 60 s timeouts and 6 substitutions, extra unknown keys (ignored and passed through), keys missing (defaults), unsupported value (`set_points` 21, `sets_to_win` 1, `timeouts_per_set` 3, `technical_timeouts` true), higher MAJOR; plus result cases (2:0 and 2:1 valid in best of 3; 3:1 refused in best of 3; 2:1 refused in best of 5).

## Non-goals

- No UI (S159).
- No time-limited matches (`timeLimitMinutes` in VolleyRef stays out of the contract).
- No configurable set points, lead or liberos in v1.
- The VolleyRef side (gateway mapping, refuse-to-start, league match preparer) is work in the refereeApp repo; its spec `2026-12-22_1225-league-match-claim.md` there gets the update after owner approval.

## Legacy behaviour reference

RULE-SETS, RULE-SCORE, RULE-POINTS (best of 5) stay the default. NEW otherwise.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_match_rules.sql` | create | columns, `valid_match_rules`, `effective_match_rules`, lock trigger, `check_set_scores` with rules, live ranges, points in `league_standings`, claim header, `my_assigned_matches`, `get_match_rules` |
| `supabase/tests/match_rules.test.sql` | create | storage, lock, effective rules, validation per rules, points, RPC outputs |
| `docs/referee-app-contract.md` | change | rules section, allowed values per `format_version`, client rule, changelog |
| `test/contract/match_rules_v1_vectors.json`, `test/contract/match_rules_contract_test.dart` | create | shared vectors; the test checks the vectors against the SQL constants and the Dart parser (S159) |
| `test/contract/referee_rpc_errors_vectors.json` | change | `match_rules_locked`, `invalid_match_rules` |
| `agent_docs/error-codes.md`, `supabase/CLAUDE.md` | change | docs rule |

## Service API

None (S159).

## Controller API

None.

## l10n keys

None (S159).

## Acceptance criteria

- [x] Every existing league gets `{"format_version":1}`; every existing pgTAP file passes, including `referee_link_rpcs` and `referee_result_proposals` (best of 5 unchanged).
- [x] A league with `sets_to_win = 2`: 2:0 and 2:1 with valid sets are accepted from the owner and from an approved referee proposal; 3:1 is refused with the existing set-rule message style; the third set goes to 15.
- [x] A groups stage override best of 3 and a league default best of 5: group matches use 3 sets max, knockout matches 5.
- [x] `start_match` freezes the rules; changing the league rules afterwards is refused (`match_rules_locked`) and would not change the frozen snapshot anyway.
- [x] The claim header, the repeat claim, `my_assigned_matches` and `get_match_rules` return the effective rules with all v1 keys; a viewer gets `not_match_referee` from `get_match_rules`.
- [x] `valid_match_rules` refuses every unsupported value of a known key in the vectors, accepts extra unknown keys, and `get_match_rules` returns those extra keys unchanged.
- [x] Standings: 2:0 gives 3 points, 2:1 gives 2 and 1.

## Tests to write

- `supabase/tests/match_rules.test.sql`
- `test/contract/match_rules_contract_test.dart`

## Open questions

- Owner entry of a result without a snapshot (match never started in VolleyRef): the snapshot is written at entry. Default: yes, so a later rules change cannot reinterpret an old result.

## Done when

- [x] `supabase test db` and `flutter test` green
- [x] Contract page updated with a changelog entry
- [ ] The refereeApp session informed (in the coordinator's final report)
- [x] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR

## Backtrack

- `valid_match_rules(jsonb)` returns the normalised jsonb (it does not return a boolean) and raises `invalid_match_rules` (P0001); a non-object or null is refused on the write side. The tolerant "null or non-object means defaults" rule is `complete_match_rules`. Reason: the spec says it normalises `2.0` to `2` and refuses the rest with `invalid_match_rules`.
- Extra internal helpers (no client execute): `match_rules_defaults`, `complete_match_rules`, `resolve_match_rules(league, stage, snapshot)`. `effective_match_rules(match_id)` is internal too; clients read the rules through the claim header, `my_assigned_matches` and `get_match_rules`.
- A stage override replaces the league rules object as a whole (it is not merged key by key), as "else" in the spec reads; S159 must copy the league keys it wants to keep.
- `start_match` resolves the rules from stage and league and ignores any old snapshot; `abort_live_match` is replaced to clear `matches.match_rules` (not listed in the spec), so a restart freezes the rules of that time. The lock also treats clearing a stage override as a change.
- The three-argument `check_set_scores(jsonb, smallint, smallint)` stays as a wrapper for best of 5 (existing tests check its signature and grants); the four-argument form takes the rules. Its messages carry the numbers (`total sets must be between % and %`, `winner must have % sets and loser must have 0-% sets`); text for best of 5 is unchanged. `test/contract/referee_rpc_errors_vectors.json` lists the templates and also `get_match_rules`, `valid_match_rules`, `guard_league_match_rules`, `guard_stage_match_rules`.
- The league lock errors use 42501 (`match_rules_locked`), like `league_format_locked` (S150).
- A result that makes the match FINISHED without a snapshot (owner entry) writes the snapshot in `validate_set_scores` (answers the open question: yes). Matches finished before this migration keep a null snapshot and read the league rules, which are locked by the finished match.
- `my_assigned_matches` is dropped and created again (new column `rules`), same grants.
- Standings: the points case maps 2:0 to 3, 2:1 to 2 and 1:2 to 1 by score; best of 5 scores are unchanged.
- The Dart parser of S159 does not exist yet: `match_rules_contract_test.dart` checks the vectors against the SQL constants and a small reference reader in the test. Added `test/CLAUDE.md` map lines (docs rule).
- Spec Status and the roadmap row were set to Done by the coordinator after verification; iteration 2 aligned contract sections 3.2, 3.3, 3.4 and 3.6 with 3.9.
- Review fixes (follow-up run `s158-review-fixes`): a result entered as a final score only (`FINISHED` with `home_score` and `away_score`, no `set_scores`) is checked against `sets_to_win` (winner has `sets_to_win` sets, loser fewer, same message as the set check) when the match is inserted as FINISHED or becomes FINISHED (not on later updates of a finished row: `guard_finished_result` lets only `correct_match_result` change a result, and that always sends `set_scores`); this covers the owner path (the approved-proposal path always has `set_scores`). Standings therefore never score an invalid final score. A fixture of `finished_match_guards.test.sql` (a FINISHED 2:1 in a best of 5 league) was changed to 3:2, because it was invalid under this rule.
- The snapshot is written exactly when a match is inserted as `FINISHED` or updated to `FINISHED` while its snapshot is null (and by `start_match`); not for `set_scores` on a SCHEDULED match (checked against the effective rules without storing them), and not on later updates of a finished row, so a match finished before S158 keeps a null snapshot. The same transition is when a final score without sets is checked.
- Known limit (review F8): a set played after one side has reached `sets_to_win` is accepted (`[25-20, 25-20, 13-15]` as 2:1 in best of 3), as best of 5 accepted a fourth set after three won sets before S158. The home team then gets the points of a 2:1 win. No code change; owners decide whether a later step refuses it.
- Race (review D8): `start_match` locks the league row and the stage row with `FOR NO KEY UPDATE` before it freezes the rules (`FOR SHARE` deadlocked two starts in one league, because the after-update trigger on `matches` updates the league row; two starts now queue), so a concurrent rules change either waits and its guard sees the started match, or commits first and is read by the start. The owner entry (`validate_set_scores`) does not take this lock: a rules change racing with an owner entry on a never started match is a known limit.
- Standings (review): `league_standings` counts `wins` and `points` for `FINISHED` matches only (`losses` already did), so scores written on an unfinished match give nothing.
- Known limit (review F5): a match can still become `FINISHED` with a missing score (no scores at all, or only one) and then locks the rules and gets a snapshot; this was so before S158. Owners decide whether a later step requires both scores.
- Known limit (review architect F3): the rules override sits on the stage, so the granularity is per stage, not per round or per match. A league has one knockout stage, so "semifinals best of 3 and the final best of 5" cannot be set; the owner decides whether S151 or S159 adds a final-only override.
- `lib/domain` (Dart standings, `matchPoints`, `isValidFinalScore`) still knows best of 5 only; the view gives best of 3 points. Updating the Dart rules is not in S158 (later tournament specs, S159 onward).
- `check_set_scores` keeps the literal margin 2 (and its messages) although `min_lead` is a rules key: format_version 1 allows only 2, and a message template with the margin would change the messages the contract and VolleyRef list.
- `hitl-todo.md` got the S158 hand-off line (copy the vectors into the referee repo, VolleyRef refuses to start with unsupported rules).
