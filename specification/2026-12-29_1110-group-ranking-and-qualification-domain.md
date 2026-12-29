# S147 Group ranking, tie-breaks and qualification (pure Dart)

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S147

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

- [ ] Two teams equal on points but with more wins: more wins ranks first.
- [ ] Equal points and wins: set ratio decides; then small-point ratio, but only when all their matches have set scores (otherwise skipped).
- [ ] Three teams equal on everything above: the mini table of their mutual matches decides; a remaining tie is marked `equalToPrevious`.
- [ ] A remaining tie across the qualification line (one qualifies, one does not), or between two teams of the best-next pool, is in `blockingTies`; with `manualRanks` for those teams it is gone.
- [ ] A remaining tie between two qualified teams of the same rank and group tier that changes their seed is blocking; a tie between two eliminated teams is not.
- [ ] 15 teams in groups 4, 4, 4, 3 with `q = 1, k = 2`: the best two second-placed teams are chosen on totals after dropping their results against the 4th-placed team of their group, so a 4-team group's runner-up gains nothing from its extra match; groups 5, 5, 5 drop nothing.
- [ ] `qualificationOptions([4, 4, 4, 3])` contains `(2, 0, 8, 8, 0)` and `(1, 0, 4, 4, 0)` flagged as no-bye; `([5, 5, 5])` contains `(2, 0, 6, 8, 2)`.
- [ ] League RULE-SORT tests (`sort_standings_test.dart`) still pass unchanged.

## Tests to write

- `test/domain/tournament/group_ranking_test.dart`
- `test/domain/tournament/qualification_test.dart`
- `test/domain/standings/compute_standings_test.dart` (extended)

## Open questions

- None (S145 Q2 decided: FIVB method).

## Done when

- [ ] `flutter analyze` clean, `flutter test` green with the tests above
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
