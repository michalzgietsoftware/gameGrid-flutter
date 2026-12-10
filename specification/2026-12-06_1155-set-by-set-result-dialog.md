# S36 Set-by-set result dialog

**Status:** Done | **Release:** v0.5.0 Results & Standings | **ID:** S36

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

- [x] Inputs accept digits only and clamp to 99.
- [x] Autofill on blur (focus leaves a set): only one side filled; target = 25 (15 for set 5); entered >= target: unchanged; entered < target-1: opponent = target; else opponent = entered + 2 (capped 99).
- [x] When a team has 3 sets all inputs are disabled; clear (X) button per filled set re-enables.
- [x] Per-set error hidden while that set's field is focused; form error only after the first submit attempt; Save disabled until `validateMatch` is valid.
- [x] Existing set scores of the match are preloaded (parity; see S35 policy).
- [x] Submit sends derived `homeScore/awayScore` and only the filled sets; success snackbar 'Match result saved successfully!' and the dialog closes; error shows message and first field error.

## Tests to write

- `test/domain/scoring/autofill_test.dart`: table incl. 24 -> 26, 25 -> 25 unchanged, 10 -> 25, set 5 variants
- `test/controllers/set_entry_controller_test.dart`: 3:0, 3:2, gap, disabled after 3 sets, submit error
- `test/pages/league/add_result_dialog_test.dart`: typing flow with blur autofill and Save enablement

## Open questions

- Fifth-set rule: row index 4 is always the tie-break even when the match is already decided earlier (cannot happen once disabled). Same as old.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only (open: round 2 is not committed yet)

## Backtrack

Recorded during implementation of round 1 (domain rule and controller; the dialog page is round 2):

- `lib/domain/scoring/autofill.dart` also exports `maxSetScore = 99`. The digit filter and clamp are in the controller (`_parseInput`), not in `autofill`, so `autofill` stays a pure function of the draft and the set index.
- `SetEntryController` also exports `setRowCount = 5`. The constructor takes `MatchService` as the first argument (as named in the Controller API). `leagueId` and `match` are public final fields.
- `isSetEnabled(int index, bool homeSide)` returns `!matchWon` for both sides; the `homeSide` parameter is kept for per-side binding in the page. No separate `locked` getter.
- `submit()` while a submit is in flight returns the pending `Future<Result<Match>>` of the first call (no second service call, same result), not an error.
- `canSave` is validity only (`validateMatch` valid). It does not include the in-flight state; the page disables the button with `isSubmitting`.
- Invalid form: `Err(Validation)` with `fieldErrors` `set1`..`set5` mapped to the `SetErrorCode` name for each set error, and `message` set to the `MatchFormError` name. These are codes, not localised text; the page maps them.
- Preload keeps at most the first five stored sets (the database allows at most five).
- `homeWins`/`awayWins` count sets as `validateMatch` does, so a set with a per-set error still counts for its higher score in the live preview.
- No l10n keys were needed by the controller; none added in round 1.

Recorded during implementation of round 2 (dialog, wiring, tests):

- Files: the set rows and the error text mapping are in `lib/pages/league/add_result_sets.dart` (a second file, to keep the dialog under 400 LOC). The dialog entry point is `showAddResultDialog(context, {matches, leagueId, match})` returning `Future<bool>`, not a route: a `Dialog` (max 560 dp) on wide screens (`isWide`), `Dialog.fullscreen` on phones. The snackbar `resultSaved` is shown by the entry point on a messenger captured before the dialog opens.
- Row wiring: `ScheduleTab` takes `canEnterResults` and `onResultSaved` and reads `Dependencies.of(context).matches` itself (no service passed through the page). The league page passes `LeagueRules(flags).canEnterResults(league)`. Rule: not archived (`archivedAt == null`). Legacy DLG-ADD-RESULT opens for every match, FINISHED included; match status is only SCHEDULED or FINISHED, so the status is not checked. The overwrite of a FINISHED match is governed by `kAllowResultOverwrite` (S35), not by this rule.
- After a saved result the tab calls `ScheduleListController.refresh()` (silent: no loading state, the date filter and the list on screen are kept; a failed refresh keeps the list; a load that started later wins) and then `onResultSaved`. The league page does not wire `onResultSaved` yet; S41 hooks standings refresh there.
- `MatchRow` gets `onTap`. With `onTap` the row is an InkWell with an add icon (no result) or edit icon (result), and the button semantics label `Add result` / `Edit result`.
- Extra l10n keys beyond the table, in both ARB files: `resultSetHomeScore`, `resultSetAwayScore` (field accessibility labels, `Set {n} home score`), `resultActionAdd`, `resultActionEdit` (row labels). The fields show the accessibility label as their visible label; team names are not repeated in the fields.
- Focus: each set row is wrapped in a `Focus` that cannot take focus. Its focus change is the "leaves the set row" signal, so moving between the home and away field does not autofill. The per-set error is hidden while the row has focus.
- Lock (owner review, iteration 2): `matchWon` counts only complete, valid sets (`validateSet` returns null) outside the focused row (`focusSet` / `blurSet`, called by the dialog's row focus). A set being typed never locks itself: `25`, `2` (25:2 is a valid set under the rules, so it is excluded while focused), `0` keeps the fields enabled and the lock applies on the blur after 25:20. The focused row is never disabled, because the lock cannot start while another row has focus. Save and `canSave` are unchanged (`validateMatch`), and `homeWins` / `awayWins` (live preview) still count as `validateMatch` does.
- Locked hint: while the inputs are locked, an info line `resultLockedHint` ("Clear a set to edit") shows under the "Set Scores" heading. New keys in both ARB files: `resultLockedHint` (EN and PL) with `@description` in EN.
- Clear button: it sits inside the row's focus scope, so pressing it is not leaving the row. No autofill runs; the dialog clears the set through `clearSet` and both fields are emptied directly (the field may keep focus on some platforms).
- Form error: `formError` is still only set after a `submit` attempt (acceptance criterion). Save is disabled while the form is invalid, so it is never reached from the UI. Owner review (iteration 2): a separate `formHint` (the same `MatchFormError`, computed without the attempt rule) shows under the sets-entered counter as soon as one set is filled, so the user sees why Save is off. It is muted text; after an attempt the same text is shown in the error colour.
- Failure: `appErrorMessage` plus the first field error (`firstFieldErrorText`) from a `Validation` error. A `Validation` cannot occur from the UI today, because Save is disabled when invalid.
- Tests: `test/pages/league/add_result_dialog_test.dart` (10 widget tests), new groups in `schedule_tab_test.dart` (tap, reload, callback) and `match_row_test.dart`, and `canEnterResults` in `league_rules_test.dart`.

Recorded during iteration 3 (review minors):

- Gap case accepted: with set 1 empty and sets 2 to 4 won 3:0, the lock counts the complete valid sets regardless of the gap, so all fields are locked. `canSave` stays false (the gap is a set error), and clearing a set unlocks the form. Covered by a controller test (`gap case`).
- `ScheduleListController.refresh()` is a no-op while a load is in flight, and its token moves only when the refresh succeeds. A load that started during the refresh wins over the refreshed data. Covered by three controller tests.
- The dialog's row focus callback returns early when the dialog is closing or no longer mounted.
