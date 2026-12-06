# S36 Set-by-set result dialog

**Status:** Draft | **Release:** v0.5.0 Results & Standings | **ID:** S36

**Depends on:** `2026-12-06_1150-match-result-service.md`, `2026-12-06_1140-match-model-and-schedule-list.md`

## TLDR

The 'Add match result' dialog: five set rows, auto-fill of the opponent score on blur, live set-won preview, disable after 3 sets, per-set and form errors, clear-set buttons, Save disabled until valid.

## Goal

Parity with DLG-ADD-RESULT.

## Non-goals

- No simple-score mode (S37).
- No standings refresh logic (S41 listens to the controller).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DLG-ADD-RESULT (all bullets), RULE-SETS, e2e `set-scoring.spec.ts`, `AddResultDialog.test.tsx` (`reference-code` does not contain it; behaviours listed in the inventory).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/controllers/set_entry_controller.dart` | create | owns five `SetDraft`s, autofill, validation, derived score, submit |
| `lib/pages/league/add_result_dialog.dart` | create | dialog (wide) / full-screen page (phones) |
| `lib/pages/league/schedule_tab.dart` | change | row tap opens the dialog |
| `lib/domain/scoring/autofill.dart` | create | pure `SetDraft autofill(SetDraft, int setIndex)` |

## Service API

None in this spec.

## Controller API

```dart
class SetEntryController extends ChangeNotifier {
  SetEntryController(this._matches, this.leagueId, this.match);
  List<SetDraft> get sets;                  // always 5
  int get homeWins, awayWins; bool get matchWon; bool get canSave;
  Map<int,SetErrorCode> get setErrors; MatchFormError? get formError;
  void setScore(int index, {String? home, String? away});
  void onBlur(int index);   // autofill
  void clearSet(int index);
  Future<Result<Match>> submit();
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `resultDialogTitle` | Add match result | Dodaj wynik meczu |
| `resultSet` | Set {n} | Set {n} |
| `resultSetsEntered` | {count} of 5 sets entered | Wpisano {count} z 5 setów |
| `resultScores` | Set Scores | Wyniki setów |
| `resultSaved` | Match result saved successfully! | Wynik meczu zapisany! |
| `resultClearSet` | Clear set {n} | Wyczyść set {n} |

## Acceptance criteria

- [ ] Inputs accept digits only and clamp to 99.
- [ ] Autofill on blur (focus leaves a set): only one side filled; target = 25 (15 for set 5); entered >= target: unchanged; entered < target-1: opponent = target; else opponent = entered + 2 (capped 99).
- [ ] When a team has 3 sets all inputs are disabled; clear (X) button per filled set re-enables.
- [ ] Per-set error hidden while that set's field is focused; form error only after the first submit attempt; Save disabled until `validateMatch` is valid.
- [ ] Existing set scores of the match are preloaded (parity; see S35 policy).
- [ ] Submit sends derived `homeScore/awayScore` and only the filled sets; success snackbar 'Match result saved successfully!' and the dialog closes; error shows message and first field error.

## Tests to write

- `test/domain/scoring/autofill_test.dart`: table incl. 24 -> 26, 25 -> 25 unchanged, 10 -> 25, set 5 variants
- `test/controllers/set_entry_controller_test.dart`: 3:0, 3:2, gap, disabled after 3 sets, submit error
- `test/pages/league/add_result_dialog_test.dart`: typing flow with blur autofill and Save enablement

## Open questions

- Fifth-set rule: row index 4 is always the tie-break even when the match is already decided earlier (cannot happen once disabled). Same as old.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
