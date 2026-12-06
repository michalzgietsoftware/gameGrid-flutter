# S34 Volleyball score validation (pure Dart port)

**Status:** Draft | **Release:** v0.5.0 Results & Standings | **ID:** S34

**Depends on:** `2026-12-06_0915-result-and-app-error-types.md`

## TLDR

Port `validateMatchScores`, the per-set rules, `calculateMatchPoints` and the valid-final-score table to pure Dart with typed error codes (localised later). This is the single implementation used by the result dialog, simple entry and (v0.9.0) referee submission.

## Goal

Identical accept/reject decisions to the old validator, the zod schema and the DB trigger `validate_set_scores`.

## Non-goals

- No UI, no persistence.
- No other sports or configurable set rules (Backlog).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- RULE-SETS, RULE-SCORE, RULE-POINTS, DLG-ADD-RESULT (validation part), `reference-code/setScoresValidator.ts`, `reference-code/validators.ts`, `reference-code/services/standings.service.ts#calculateMatchPoints`, SQL trigger in `reference-code/sql/20251030145244_add_set_scores_to_matches.sql`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/scoring/set_rules.dart` | create | `SetErrorCode validateSet(int home, int away, {required bool isFifthSet})` (null = valid) |
| `lib/domain/scoring/match_validation.dart` | create | `MatchValidation validateMatch(List<SetDraft> sets)` returning per-set errors and a form error |
| `lib/domain/scoring/match_points.dart` | create | `int matchPoints({required int setsWon, required int setsLost})`, `bool isValidFinalScore(int home, int away)` |
| `lib/domain/scoring/set_draft.dart` | create | `SetDraft {int? home, int? away}` with parsing of strings |

## Service API

```dart
enum SetErrorCode { equalScores, belowTarget, leadTooSmall, deuceMustBeTwo, gap, bothRequired, afterFinished }
enum MatchFormError { tooFewSets, notFinished, countMismatch }
SetErrorCode? validateSet(int home, int away, {required bool isFifthSet});
MatchValidation validateMatch(List<SetDraft> sets); // {bool isValid, Map<int,SetErrorCode> setErrors, MatchFormError? formError, int homeWins, int awayWins}
```

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `setErrorEqual` | Scores must be different. | Wyniki muszą się różnić. |
| `setErrorBelowTarget` | Winner must score at least {target} points. | Zwycięzca musi zdobyć co najmniej {target} punktów. |
| `setErrorLead` | Winner must have at least a 2-point lead. | Zwycięzca musi mieć co najmniej 2 punkty przewagi. |
| `setErrorDeuce` | When the winning score is above {limit}, the point difference must be exactly 2. | Gdy zwycięski wynik jest powyżej {limit}, różnica musi wynosić dokładnie 2. |
| `setErrorGap` | Sets must be filled sequentially without gaps. | Sety należy wypełniać po kolei, bez przerw. |
| `setErrorBothRequired` | Both scores must be filled. | Oba wyniki muszą być wypełnione. |
| `setErrorAfterFinished` | No score should be entered after the match is finished. | Nie wpisuj wyników po zakończeniu meczu. |
| `matchErrorTooFew` | At least 3 sets must be filled. | Wypełnij co najmniej 3 sety. |
| `matchErrorNotFinished` | The match is not finished yet. One team must win 3 sets. | Mecz nie jest zakończony. Jedna drużyna musi wygrać 3 sety. |
| `matchErrorCount` | The number of sets won does not match the number of sets played. | Liczba wygranych setów nie zgadza się z liczbą rozegranych. |

## Acceptance criteria

- [ ] `validateSet`: equal -> `equalScores`; winner < target (25, or 15 for set index 4) -> `belowTarget`; lead < 2 -> `leadTooSmall`; winner > target and lead != 2 -> `deuceMustBeTwo`.
- [ ] `validateMatch`: gaps -> `gap`; half-filled set -> `bothRequired`; set after the match is decided -> `afterFinished`; < 3 filled -> `tooFewSets`; no team with 3 sets -> `notFinished`; sets won + lost != sets played -> `countMismatch`.
- [ ] `isValidFinalScore` accepts exactly 3:0, 3:1, 3:2, 2:3, 1:3, 0:3.
- [ ] `matchPoints`: 3:0 and 3:1 -> 3, 3:2 -> 2, 2:3 -> 1, 0:3 and 1:3 -> 0; throws `ArgumentError` for negative or impossible results (messages as in the old function).
- [ ] Vectors: 25:23 ok; 25:24 `leadTooSmall`; 26:24 ok; 27:24 `deuceMustBeTwo`; 24:26 ok; 15:13 in set 5 ok; 15:14 set 5 `leadTooSmall`; 25:20 in set 5 `deuceMustBeTwo`; 16:14 set 5 ok; 14:12 set 5 `belowTarget`.
- [ ] Pure Dart: no Flutter import.

## Tests to write

- `test/domain/scoring/set_rules_test.dart`: vector table incl. fourth vs fifth set
- `test/domain/scoring/match_validation_test.dart`: 3:0, 3:1, 3:2, 2:3, 4 sets with 2:2, gap, trailing set
- `test/domain/scoring/match_points_test.dart`: all six results + invalid

## Open questions

- Standard FIVB rules also allow 25-point sets to end at any 2-point lead (already covered) but the old code limits scores to 0..99 (DB trigger). Keep the 0..99 clamp in the UI (S36) and the trigger as final guard.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
