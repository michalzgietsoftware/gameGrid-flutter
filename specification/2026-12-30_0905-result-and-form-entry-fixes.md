# S164 Result and form entry fixes

**Status:** Done | **Release:** v0.9.3 Polish after the v0.9.2 test | **ID:** S164

**Depends on:** `2026-12-29_1500-ui-polish-after-admin-panel-review.md`

## TLDR

Three input bugs from the owner test of v0.9.2 (2026-12-29). The result dialog counts an invalid set as won: with set 1 at 25:24 (shown in red as "Winner must have at least a 2-point lead") the header already reads `1 : 0`. The Add team dialog does not focus the name field, and Enter in it does not save while the suggestion list is shown. The Create New League dialog keeps its "required" errors after the fields are filled, until the next submit.

## Goal

What the forms show matches what will be saved, and the keyboard path works.

## Non-goals

- Changing the set rules (`validateSet`) or what Save sends.
- Redesigning the result dialog (S166 and S167 cover layout).

## Legacy behaviour reference

S36 (set-by-set entry), S98 (team search in the team dialog), S20 (create league form). NEW behaviour only where listed below.

## Design notes

- **Set counter.** `validateMatch` (`lib/domain/scoring/match_validation.dart`) adds a win for every filled set before the set's own error is known. The live preview (`SetEntryController.homeWins` / `awayWins`) and the `matchFinished` check count only sets with no error. Save is unchanged: it still refuses any error. `resultSetsEntered` keeps counting filled sets.
- **Team dialog focus.** The name field gets `autofocus: true` (add and edit).
- **Team dialog Enter.** Enter in the name field: when the suggestion list is open, Enter does what a tap on the highlighted row does (the first row is "Add <name> as a new team", so Enter keeps the typed name and saves); with the list closed, Enter moves to the logo field as today. Enter in the logo field saves (unchanged).
- **Create league errors.** A field's error clears as soon as the field changes; the other fields keep theirs until the next submit.

## Files to create / change

| Path | Purpose |
|---|---|
| `lib/domain/scoring/match_validation.dart` | count only error-free sets as won |
| `lib/pages/league/team_dialog.dart` | autofocus and Enter handling |
| `lib/pages/league/team_suggestions.dart` | the highlighted row and its Enter action |
| `lib/controllers/create_league_controller.dart` | clear a field error on change |
| `lib/pages/dashboard/create_league_dialog.dart` | wire the change callbacks |

## Service API

None.

## Controller API

`CreateLeagueController.nameChanged()` and `seasonChanged()` (or one `fieldChanged(field)`), clearing that field's error.

## l10n keys

None.

## Acceptance criteria

- [x] With sets 25:24, 25:18 the preview shows `1 : 0` (only set 2 counts); with 25:20, 25:18 it shows `2 : 0`.
- [x] Save stays disabled while any set has an error (unchanged).
- [x] Opening Add team focuses the name field.
- [x] Typing a new name and pressing Enter twice saves the team.
- [x] In Create New League, typing into an empty name field after a failed submit removes its error; the season error stays until the season changes.

## Tests to write

- `test/domain/scoring/match_validation_test.dart`: invalid set not counted, `matchFinished` only on three valid sets.
- `test/controllers/set_entry_controller_test.dart`: the preview counters.
- `test/pages/league/team_dialog_test.dart`: autofocus, Enter with the list open saves the typed name.
- `test/controllers/create_league_controller_test.dart`: per-field error clearing.

## Open questions

None.

## Done when

The standard checklist.

## Backtrack

- `lib/pages/league/team_suggestions.dart` is not changed. The Enter action reuses the dialog's existing new-team row action (`_chooseNewTeam`) from `lib/pages/league/team_dialog.dart`, so the list widget needed no new parameter. Reason: the row's tap behaviour is unchanged, and Enter is a field key, which the dialog owns.
- Enter in the name field with the list shown runs the new-team row action and then saves (the spec's "keeps the typed name and saves"). A tap on a row is unchanged: it does not save. With the list closed (or fewer than 3 letters, or in edit mode) Enter moves focus to the logo field as before. The acceptance line "Enter twice saves the team" is read as this single Enter with the list open, the reading the Tests section states ("Enter with the list open saves the typed name").
- `CreateLeagueController.setStartDate` also clears the start date error, because the start date is a field whose change clears its error. Added beside the spec's `nameChanged()` and `seasonChanged()`, which are the controller API the spec allows.
- `test/domain/scoring/match_validation_test.dart` and the existing gap assertion: a set with a gap error no longer counts as won (the design note's "count only sets with no error"). The gap test's tally moves from 3 to 1 and the "a set error hides the form error" tally from 3 to 2; these are the old assertions of the bug, changed to the new rule.
