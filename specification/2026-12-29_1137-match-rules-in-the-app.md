# S159 Match rules in the app: model, scoring, result entry and settings form

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S159

**Depends on:** `2026-12-06_1205-standings-domain-calc-and-sort.md`, `2026-12-29_1127-match-rules-schema-and-contract.md`, `2026-12-29_1135-tournament-service-and-models.md`

## TLDR

The app side of S158: a `MatchRules` model with the v1 parser (unknown keys ignored, missing keys defaulted, unsupported values refused), scoring and standings in Dart that follow the rules instead of a fixed best of 5, result dialogs that offer 2 or 3 won sets, and a reusable rules form (sets to win, timeout length, substitutions) used by the league settings, the create dialog (S154) and the stage settings.

## Goal

1. `MatchRules` (`lib/models/match_rules.dart`): the keys GameGrid reads are declared in one place (S158 table); `fromJson` ignores unknown keys but keeps them in `extra` so `toJson` writes them back unchanged; an absent key takes the default; a known key with the wrong type or `null` is unsupported; an integral number (`2.0`) reads as an integer; `rules` null or not an object gives the defaults; `League.matchRules`, `LeagueStage.matchRules`, `Match.matchRules`.
2. Domain: `set_rules.dart`, `match_validation.dart`, `match_points.dart`, `autofill.dart` and `compute_standings.dart` take a `MatchRules` (default best of 5), so best of 3 validates and scores like the database.
3. Result entry (`add_result_dialog.dart`, `add_result_sets.dart`, `add_result_simple.dart`, `correct_result_dialog.dart`): sets and final score options from the match's effective rules (2:0, 2:1, 1:2, 0:2 for best of 3).
4. `MatchRulesForm` component and a "Match rules" item in the league settings (owner, admin), disabled with a hint once a match in that scope has started.
5. `LeagueService.updateMatchRules` and `TournamentService.configureStage` carry the rules; `match_rules_locked` maps to a conflict.

## Non-goals

- No change to the S158 rules set (no set points, no time limit).
- No rules editing in VolleyRef.

## Legacy behaviour reference

RULE-SETS, RULE-SCORE, RULE-POINTS stay the default (best of 5).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/match_rules.dart` | create | model and parser |
| `lib/domain/scoring/*.dart`, `lib/domain/standings/compute_standings.dart` | change | rules parameter |
| `lib/pages/league/add_result_*.dart`, `lib/pages/league/correct_result_dialog.dart` | change | sets from rules |
| `lib/components/match_rules_form.dart` | create | form |
| `lib/pages/league/match_rules_dialog.dart`, league settings entry | create / change | settings |
| `lib/services/league_service.dart`, `lib/services/supabase/supabase_league_service.dart`, `test/fakes/fake_league_service.dart` | change | `updateMatchRules` |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| tests listed below | create / change | |

If the slice passes 8 product files, split it into "model and scoring" and "forms and dialogs" and record that under Backtrack.

## Service API

```dart
Future<Result<League>> updateMatchRules(String leagueId, MatchRules rules); // LeagueService
```

## Controller API

`MatchRulesController` (state of the form and save); existing result controllers read `match.effectiveRules`.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `matchRulesTitle` | Match rules | Zasady meczu |
| `matchRulesSetsToWin` | Sets to win | Sety do wygrania |
| `matchRulesBestOf3` | 2 (best of 3) | 2 (do dwóch wygranych setów) |
| `matchRulesBestOf5` | 3 (best of 5) | 3 (do trzech wygranych setów) |
| `matchRulesTimeout` | Timeout length | Długość przerwy na żądanie |
| `matchRulesSeconds` | {count} s | {count} s |
| `matchRulesSubstitutions` | Substitutions per set | Zmiany w secie |
| `matchRulesLocked` | Rules cannot change after the first match has started. | Zasad nie można zmienić po rozpoczęciu pierwszego meczu. |
| `matchRulesStageOverride` | Different rules for this stage | Inne zasady dla tej fazy |
| `conflictMatchRulesLocked` | The match rules are locked: a match has already started. | Zasady meczu są zablokowane: mecz już się rozpoczął. |

## Acceptance criteria

- [ ] `MatchRules.fromJson` passes every case of `test/contract/match_rules_v1_vectors.json` (accepted with defaults, ignored unknown key, refused unsupported value and higher MAJOR).
- [ ] Domain scoring and standings with best of 3 match the S158 vectors (2:0 = 3 points, 2:1 = 2 and 1, 3:1 refused); all existing best-of-5 tests pass unchanged.
- [ ] The result dialog of a best-of-3 match offers three set rows, the third to 15, and refuses 2:2.
- [ ] The rules form is disabled with `matchRulesLocked` once a match has started; a viewer does not see it.
- [ ] EN and PL, phone width 360.

## Tests to write

- `test/models/match_rules_test.dart`
- `test/domain/scoring/match_validation_test.dart`, `test/domain/scoring/match_points_test.dart`, `test/domain/standings/compute_standings_test.dart` (extended)
- `test/pages/league/add_result_dialog_test.dart` (extended)
- `test/components/match_rules_form_test.dart`

## Open questions

None.

## Done when

- [ ] `flutter analyze` clean, `flutter test` green with the tests above
- [ ] Strings in both ARB files, `flutter gen-l10n` run
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
