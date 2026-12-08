# S38 Standings calculation and sort (pure Dart)

**Status:** Done | **Release:** v0.5.0 Results & Standings | **ID:** S38

**Depends on:** `2026-12-06_1145-volleyball-score-validation-domain.md`

## TLDR

Compute standings in Dart from teams and FINISHED matches (matches played, wins, losses, points, sets won/lost) and sort by points, then set ratio, then name. Computes in the client instead of reading the SQL view `league_standings`, so public pages need no extra DB objects and the view's NULL points/wins quirk is avoided. Q-06 (private standings leaking through the view) is closed: the view is `security_invoker` (squashed migrations, pgTAP `supabase/tests/standings.test.sql`); S49 keeps a Flutter-side parity test of this calculation against the view.

## Goal

Same numbers and order as the old `standings` endpoint.

## Non-goals

- No fetching (S39), no UI (S40).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- RULE-POINTS, RULE-SORT, API-STANDINGS, DB view `league_standings` in `reference-code/sql/20251010184258_views_functions_triggers.sql`, `reference-code/services/standings.service.ts` and `standings.service.test.ts`, Q-13.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/standings/standing_row.dart` | create | `StandingRow {teamId, teamName, played, wins, losses, points, setsWon, setsLost}` + `setRatio` |
| `lib/domain/standings/compute_standings.dart` | create | `List<StandingRow> computeStandings(List<Team> teams, List<Match> matches)` |
| `lib/domain/standings/sort_standings.dart` | create | `List<StandingRow> sortStandings(List<StandingRow>)` (non-mutating) |

## Service API

```dart
List<StandingRow> computeStandings(List<Team> teams, List<Match> matches);
List<StandingRow> sortStandings(List<StandingRow> rows);
```

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] Only FINISHED matches count; every team of the league appears, also with zero matches (view uses a left join).
- [x] `wins` = finished matches where the team's sets > opponent's; `losses` the reverse; `points` per `matchPoints`; `setsWon/setsLost` sum of own and opponent set counts.
- [x] Sort: points desc; set ratio desc where `setsLost == 0` -> infinity if `setsWon > 0` else 0; then team name ascending using case-insensitive comparison (`toLowerCase().compareTo`) - documented difference from JS `localeCompare` (Q-13).
- [x] Rank is the 1-based index (no shared ranks), computed in the UI/controller, not in the domain.
- [x] Function does not mutate inputs; ties are stable.

## Tests to write

- `test/domain/standings/compute_standings_test.dart`: port the vectors of `standings.service.test.ts` + a left-join case (team without matches) + cross-check against a hand-computed 4-team league
- `test/domain/standings/sort_standings_test.dart`: points, ratio with zero sets lost, name tie-break, 0:0 teams

## Open questions

- Q-13 collation: Polish names with diacritics sort differently under `localeCompare` vs plain Dart compare. Option: use `package:intl` `Collator`-like behaviour via `Intl.compare`? Recommend plain case-insensitive compare now; revisit if complaints.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One PR for this spec only

## Backtrack

Recorded during implementation (S38, round 1):

- Test file: `test/domain/standings/standing_row_test.dart` is added (value equality, hashCode, toString). The spec listed only the two compute and sort test files.
- Unknown team ids: a match side whose team id is not in `teams` gets no row. The other side still gets its row and the match counts for it. The owner decision of 2026-12-08 (deleted teams are really deleted) means no anonymised team is expected.
- Duplicate team ids in `teams`: the first entry wins (`putIfAbsent`). The spec did not say.
- Invalid counted scores (3:3, 0:0, 4:0, -1:3 on a FINISHED match): skipped, not thrown. `computeStandings` takes an optional named `onInvalid` callback (`void Function(Match)?`) that receives each skipped match; the two-argument spec API is unchanged. Reason: the DB score check (`validate_set_scores`) runs only when `set_scores` is present, so FINISHED rows with invalid final scores can exist; a throw would break the whole public standings page. The SQL view returns NULL points for them instead.
- Counting follows the spec, not the view: wins and losses count only FINISHED matches with both scores set. The view counts wins and losses for any status, and points without a status check.
- Sort stability: Dart `List.sort` is not guaranteed stable, so `sortStandings` sorts `(index, row)` pairs and breaks the final tie on the input index. The API is unchanged.
- Q-13 decision: plain `toLowerCase().compareTo` as recommended. Polish letters with diacritics such as `ł` and `ą` sort after `z`. Pinned by a test. Revisit if the owner sees complaints.
- Tests: the legacy random 30-team vector is replaced by a deterministic one. The points vectors of `standings.service.test.ts` are covered through `computeStandings` against `matchPoints` (`matchPoints` itself is already tested in `test/domain/scoring/match_points_test.dart`).
