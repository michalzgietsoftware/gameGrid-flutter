# S34 Volleyball score validation (pure Dart port)

**Status:** Done | **Release:** v0.5.0 Results & Standings | **ID:** S34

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

- [x] `validateSet`: equal -> `equalScores`; winner < target (25, or 15 for set index 4) -> `belowTarget`; lead < 2 -> `leadTooSmall`; winner > target and lead != 2 -> `deuceMustBeTwo`.
- [x] `validateMatch`: gaps -> `gap`; half-filled set -> `bothRequired`; set after the match is decided -> `afterFinished`; < 3 filled -> `tooFewSets`; no team with 3 sets -> `notFinished`; sets won + lost != sets played -> `countMismatch`.
- [x] `isValidFinalScore` accepts exactly 3:0, 3:1, 3:2, 2:3, 1:3, 0:3.
- [x] `matchPoints`: 3:0 and 3:1 -> 3, 3:2 -> 2, 2:3 -> 1, 0:3 and 1:3 -> 0; throws `ArgumentError` for negative or impossible results (messages as in the old function).
- [x] Vectors: 25:23 ok; 25:24 `leadTooSmall`; 26:24 ok; 27:24 `deuceMustBeTwo`; 24:26 ok; 15:13 in set 5 ok; 15:14 set 5 `leadTooSmall`; 25:20 in set 5 `deuceMustBeTwo`; 16:14 set 5 ok; 14:12 set 5 `belowTarget`.
- [x] Pure Dart: no Flutter import.

## Tests to write

- `test/domain/scoring/set_rules_test.dart`: vector table incl. fourth vs fifth set
- `test/domain/scoring/match_validation_test.dart`: 3:0, 3:1, 3:2, 2:3, 4 sets with 2:2, gap, trailing set
- `test/domain/scoring/match_points_test.dart`: all six results + invalid

## Open questions

- Standard FIVB rules also allow 25-point sets to end at any 2-point lead (already covered) but the old code limits scores to 0..99 (DB trigger). Keep the 0..99 clamp in the UI (S36) and the trigger as final guard.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only (not yet opened; no commit made)

## Backtrack

Deviations from this spec made during implementation (date 2026-12-08):

- The l10n keys are added to both ARB files and `lib/l10n/generated/` is regenerated, although the Files table lists only the four domain files. The keys follow the l10n section of this spec. No UI reads them yet (see TLDR).
- `MatchValidation.isValid` is a getter (true when `setErrors` is empty and `formError` is null), not a constructor field. `MatchValidation` takes its `setErrors` map as an unmodifiable copy.
- `MatchValidation.setErrors` keeps the first error found for each set index. Legacy `validateMatchScores` can push several messages for one set; the spec's `Map<int, SetErrorCode>` allows one.
- `validateMatch` follows legacy precedence: a form error is computed only when there are no set errors. A gap marks every filled set after the first empty one (legacy flag stays set), not only the next one.
- `SetDraft.parseScore` reads the legacy `parseInt` form: spaces are trimmed and the leading integer is taken ("12abc" is 12). A leading sign is accepted, so "-5" is -5. The UI only accepts digits, so this does not reach users.
- The 0..99 set-score clamp of the DB trigger is not in the domain code, following the spec's open question (the UI clamps, the trigger is the final guard).
- Legacy `validateMatchScores` also reports "A team cannot win more than 3 sets." It cannot be reached (counting stops at 3 wins) and is not ported; `MatchFormError` has the three spec codes only.
- A test file for `SetDraft` parsing (`test/domain/scoring/set_draft_test.dart`) is added; the spec lists three test files.
- The "Relevant micro maps" item names `AGENTS.md`; the repo uses `CLAUDE.md` for folder maps, so `lib/domain/CLAUDE.md` and `test/CLAUDE.md` are updated.
