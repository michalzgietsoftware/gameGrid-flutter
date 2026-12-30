# S147 Group ranking, tie-breaks and qualification (pure Dart)

**Status:** Done | **Release:** v0.10.0 Teams & managers | **ID:** S147

**Depends on:** `2026-12-06_1205-standings-domain-calc-and-sort.md`, `2026-12-29_1100-tournaments-design-record.md`, `2026-12-29_1105-tournament-groups-domain.md`

## TLDR

Pure Dart ranking for tournament groups and league playoffs: points, wins, set ratio, small-point ratio, head-to-head among the tied teams, then a tie the owner resolves by hand. It also turns the group tables into the ordered list of qualifiers (`q` per group plus the `k` best next-placed teams, compared across groups of different sizes by the FIVB method: results against the teams below the smallest group size are dropped, then totals are compared) and reports which ties block the bracket. League standings without a playoff keep RULE-SORT (S38).

## Goal

0. Walkovers (S160) count as a full win with every set 25:0.
1. `rankGroup(rows, matches, manualRanks)` returns ranked rows with an `equalTo` mark for ties that remain.
2. `qualifiers(groups, q, k)` returns the seed list and the set of blocking ties (S145 section 4).
3. `playoffQualifiers(table, n)` returns the top `n` of a league table with the same tie rules.
4. `qualificationOptions(groupSizes)` returns every valid `(q, k)` with `Q`, bracket size and byes, flagged when byes are 0.

## Non-goals

- No change to `sortStandings` or the league Standings tab for leagues without a playoff.
- No storage of the manual order (S151 `set_manual_ranks`).

## Legacy behaviour reference

RULE-POINTS (match points), RULE-SORT (kept for leagues). Backlog "Head-to-head and point-ratio tie-breakers": delivered here for tournaments and playoffs only. NEW otherwise.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/tournament/group_ranking.dart` | create | `rankGroup`, `RankedRow`, tie-break keys, head-to-head mini table |
| `lib/domain/tournament/qualification.dart` | create | `qualifiers`, `playoffQualifiers`, `qualificationOptions`, cross-group compare (FIVB method, S145 T9) |
| `lib/domain/standings/standing_row.dart` | change | add `wins`, `smallPointsFor`, `smallPointsAgainst`, `hasAllSetScores` if not present (computed in `compute_standings.dart`) |
| `lib/domain/standings/compute_standings.dart` | change | fill the new fields; league order unchanged |
| `test/domain/tournament/group_ranking_test.dart` | create | tie-break cases |
| `test/domain/tournament/qualification_test.dart` | create | S145 section 4 table and blocking ties |
| `test/domain/standings/compute_standings_test.dart` | change | new fields |

## Service API

None.

## Controller API

None. Domain API:

```dart
class RankedRow { final StandingRow row; final int rank; final bool equalToPrevious; }
List<RankedRow> rankGroup(List<StandingRow> rows, List<Match> groupMatches, {Map<String, int> manualRanks = const {}});

class SeedEntry { final String teamId; final String source; /* 'group:A:1', 'best:3:1', 'table:5' */ }
class QualificationResult { final List<SeedEntry> seeds; final List<Set<String>> blockingTies; }
QualificationResult qualifiers(Map<String, List<RankedRow>> groupsByName, {required int perGroup, required int bestNext});
QualificationResult playoffQualifiers(List<RankedRow> table, int count);

class QualificationOption { final int perGroup; final int bestNext; final int qualified; final int bracketSize; final int byes; }
List<QualificationOption> qualificationOptions(List<int> groupSizes);
```

## l10n keys

None.

## Acceptance criteria

- [x] Two teams equal on points but with more wins: more wins ranks first.
- [x] Equal points and wins: set ratio decides; then small-point ratio, but only when all their matches have set scores (otherwise skipped).
- [x] Three teams equal on everything above: the mini table of their mutual matches decides; a remaining tie is marked `equalToPrevious`.
- [x] A remaining tie across the qualification line (one qualifies, one does not), or between two teams of the best-next pool, is in `blockingTies`; with `manualRanks` for those teams it is gone.
- [x] A remaining tie between two qualified teams of the same rank and group tier that changes their seed is blocking; a tie between two eliminated teams is not.
- [x] 15 teams in groups 4, 4, 4, 3 with `q = 1, k = 2`: the best two second-placed teams are chosen on totals after dropping their results against the 4th-placed team of their group, so a 4-team group's runner-up gains nothing from its extra match; groups 5, 5, 5 drop nothing.
- [x] `qualificationOptions([4, 4, 4, 3])` contains `(2, 0, 8, 8, 0)` and `(1, 0, 4, 4, 0)` flagged as no-bye; `([5, 5, 5])` contains `(2, 0, 6, 8, 2)`.
- [x] League RULE-SORT tests (`sort_standings_test.dart`) still pass unchanged.

## Tests to write

- `test/domain/tournament/group_ranking_test.dart`
- `test/domain/tournament/qualification_test.dart`
- `test/domain/standings/compute_standings_test.dart` (extended)

## Open questions

- S145 Q2 decided: FIVB method.
- Owner decision 2026-12-29 (S145 Q8): a tie blocks only when its order changes the qualifiers or the seeding (criterion 5 stays); two separate hand orders: `manualRanks` (`manual_rank`) for ties inside a group and `crossRanks` (`cross_rank`) for ties across groups; deviations D1, D3, D5 and D6 in the Backtrack accepted by the owner.

## Done when

- [x] `flutter analyze` clean, `flutter test` green with the tests above
- [x] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR

## Backtrack

- (S147 iteration 1) `RankedRow` has a fourth, optional field `groupMatches` (default empty): the cross-group FIVB comparison in `qualifiers` must recompute totals without the matches against the teams below the smallest group size, and the signature carries no matches otherwise.
- `qualifiers` has an extra optional named parameter `crossRanks` (default empty; S147 fix run iteration 1, operator 2026-12-29): the owner's order for cross-group ties (best-next pool, same-rank seeds), separate from the in-group `manualRanks` of `rankGroup`; in-group values never settle a cross-group tie. The storage is `league_group_teams.manual_rank` (in-group order only) plus a new column `cross_rank smallint null` in `league_group_teams` (backend track, S150/S151 must add it).
- (S147 iteration 1) `StandingRow` new fields have defaults (`smallPointsFor` 0, `smallPointsAgainst` 0, `hasAllSetScores` true) and a `smallPointRatio` getter; they take part in equality. `QualificationOption` has a `noBye` getter. `group_ranking.dart` exports the helpers `splitByTotals` and `applyManualRanks` used by `qualification.dart`.
- (S147 iteration 1) Walkovers (S160) are not modelled in `Match` yet; they will count through the 3:0 / 25:0 scores S160 stores.
- Blocking rule at rank `perGroup + 1` (S147 fix run iteration 1, operator 2026-12-29, S145 section 4): an unresolved in-group tie that starts at rank `perGroup + 1` blocks only when `bestNext > 0` and one of its teams, with its comparable (trimmed) row for that choice, reaches or ties with the `bestNext`-th place of the rank `perGroup + 1` pool. A tie that starts above that rank and a tie that decides nothing follow S145 section 4. S157 must mirror this.
- Straddle rule (S147 fix run 2, iteration 1, replacing the conservative rule of fix run 1; architect F1, S145 Q8): an unresolved in-group tie that straddles the smallest group size (positions `smallest` and `smallest + 1`) in a bigger group blocks only when the outcome changes: for each choice of which tied teams stay inside the smallest size, the kept teams are placed first, the trimmed rows replace the group's comparable rows, and the same seed selection runs (rank classes, `crossRanks`, the best-next pool). The tie blocks when the seeds or the open cross-group ties differ between the choices; when both are the same for every choice, any later `crossRanks` gives the same bracket, so it does not block. S157 must mirror this.
- Tie kinds and dialog order (S147 fix run 2, iteration 1; architect F2, behaviour F3): the result type is unchanged. A blocking tie whose teams are all in one group is settled by `manualRanks`; one with teams of several groups by `crossRanks`. While an in-group tie is open, the cross-group checks use its name-order stand-in (the team `rankGroup` lists first), so the list of blocking ties can change after a tie dialog; callers (S155, S157) recompute it after each dialog until it is empty.
- Extra test file (S147 fix run 2, iteration 1; architect F4, repo-rules F1): the tie-rule tests are in `test/domain/tournament/qualification_ties_test.dart`, not in the Files table, so that `qualification_test.dart` stays under the 500-line warning.
- Validations (S147 fix run, iteration 1; completed in fix run 2, iteration 1): `qualifiers` throws `ArgumentError` for no groups at all, `perGroup < 1`, `perGroup > smallest - 1`, `bestNext < 0`, `bestNext >= groups` (S145 `k <= g - 1`) and `groups * perGroup + bestNext < 2` (S145 `Q >= 2`), and when a group bigger than the smallest one has played matches but its rows carry no `groupMatches`; `playoffQualifiers` throws `ArgumentError` for `count < 2` (S145 section 4) and `count` above the number of teams.
- Known limit (S147 fix run 2 behaviour review F1; owner 2026-12-30 accepted to commit and record it): each straddling tie is checked with the other groups at their name-order stand-ins, so two straddling ties in two different bigger groups (for example groups 5, 5, 4) are never checked together; in a rare case they can change a seed together while neither blocks alone, and the bracket then follows name order. S155 and S157 must know it; a fix would check the straddles together (more combinations).
