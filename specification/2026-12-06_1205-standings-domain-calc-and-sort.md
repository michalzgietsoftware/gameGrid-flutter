# S38 Standings calculation and sort (pure Dart)

**Status:** Draft | **Release:** v0.5.0 Results & Standings | **ID:** S38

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

- [ ] Only FINISHED matches count; every team of the league appears, also with zero matches (view uses a left join).
- [ ] `wins` = finished matches where the team's sets > opponent's; `losses` the reverse; `points` per `matchPoints`; `setsWon/setsLost` sum of own and opponent set counts.
- [ ] Sort: points desc; set ratio desc where `setsLost == 0` -> infinity if `setsWon > 0` else 0; then team name ascending using case-insensitive comparison (`toLowerCase().compareTo`) - documented difference from JS `localeCompare` (Q-13).
- [ ] Rank is the 1-based index (no shared ranks), computed in the UI/controller, not in the domain.
- [ ] Function does not mutate inputs; ties are stable.

## Tests to write

- `test/domain/standings/compute_standings_test.dart`: port the vectors of `standings.service.test.ts` + a left-join case (team without matches) + cross-check against a hand-computed 4-team league
- `test/domain/standings/sort_standings_test.dart`: points, ratio with zero sets lost, name tie-break, 0:0 teams

## Open questions

- Q-13 collation: Polish names with diacritics sort differently under `localeCompare` vs plain Dart compare. Option: use `package:intl` `Collator`-like behaviour via `Intl.compare`? Recommend plain case-insensitive compare now; revisit if complaints.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
