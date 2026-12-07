# S27 Team create / edit dialogs

**Status:** Done | **Release:** v0.4.0 Teams & Schedule | **ID:** S27

**Depends on:** `2026-12-06_1105-team-list-tab.md`

## TLDR

Add and Edit team forms (name required <= 100, logo URL optional valid URL), duplicate-name field error, save-changes-only on edit.

## Goal

Parity with DLG-ADD-TEAM / DLG-EDIT-TEAM.

## Non-goals

- No image upload (S29).
- S26 seam: this spec must replace the no-op `onAdd` / `onEdit` / `onDelete` callbacks that `LeagueDetailPage` passes to `TeamsTab` (`lib/pages/league/teams_tab.dart`), wiring the real dialog or action.


## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DLG-ADD-TEAM / DLG-EDIT-TEAM, RULE-STR, RULE-LOGO.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/validators/team_validators.dart` | create | `validateTeamName`, `validateLogoUrl` |
| `lib/pages/league/team_dialog.dart` | create | shared create/edit dialog |
| `lib/controllers/team_form_controller.dart` | create | form state + submit |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `teamDialogAddTitle` | Add new team | Nowa drużyna |
| `teamDialogEditTitle` | Edit team | Edytuj drużynę |
| `teamName` | Team Name | Nazwa drużyny |
| `teamLogoUrl` | Logo (URL) | Logo (URL) |
| `teamAlreadyExists` | Team already exists | Drużyna już istnieje |
| `teamAdded` | Team added successfully! | Drużyna dodana! |
| `teamUpdated` | Team updated successfully! | Drużyna zaktualizowana! |
| `validationLogoUrl` | Logo must be a valid URL | Logo musi być poprawnym adresem URL |

## Acceptance criteria

- [x] Name trimmed; empty -> 'Team name is required'; > 100 -> 'Team name cannot exceed 100 characters'.
- [x] Logo: empty becomes null; otherwise must parse as an absolute `http(s)` URI else 'Logo must be a valid URL'.
- [x] Edit only sends changed fields; saving with nothing changed just closes.
- [x] Duplicate-name conflict shows the field error 'Team already exists'; other errors show a banner.
- [x] Snackbars 'Team added successfully!' / 'Team updated successfully!'.

## Tests to write

- `test/domain/team_validators_test.dart`: boundary table
- `test/controllers/team_form_controller_test.dart`: create, edit-diff, duplicate

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One PR for this spec only

## Backtrack

Deviations from this spec made during implementation (date 2026-12-07):

- Two l10n keys were added beyond the table: `teamNameRequired` ("Team name is required") and `teamNameTooLong` ("Team name cannot exceed 100 characters"). The generic `commonRequired` gives "Team Name is required", which does not match the acceptance text.
- The submit button uses the existing `commonSave` ("Save" / "Zapisz") in both modes; no button key was added to the table, and the legacy "Save changes" text was not ported.
- `TeamsController.update` gained a `clearLogo` pass-through (default false), because the service can only clear a logo through `clearLogo`; S26 did not expose it. The change is covered by a test in `test/controllers/teams_controller_test.dart`.
- The controller API was not empty: `TeamFormController(TeamsController, {team})` with `submit({name, logoUrl})` -> `TeamSubmitOutcome` {notSent, unchanged, saved, failed} and the `fieldErrors` / `bannerError` / `isSubmitting` getters. The validators return the `TeamFieldCode` enum (`required`, `tooLong`, `duplicate`, `invalidUrl`), not display strings; `duplicate` is set from the server conflict, not by `validateTeamName`.
- The success snackbar is shown by `showTeamDialog` after the route closes (through a messenger captured before it opens), not by the controller. The dialog returns `Future<bool>`.
- An edit with nothing changed closes without a request and without a snackbar (the spec did not say whether a snackbar shows).
- `LeagueDetailPage` replaces the `onAdd` / `onEdit` no-ops with the dialog; `onDelete` stays a no-op with a seam comment for S28. `TeamsTab`'s doc comment was updated.
- Files beyond the spec table: `lib/controllers/teams_controller.dart`, `lib/pages/league/league_detail_page.dart`, `lib/pages/league/teams_tab.dart` (doc only), `lib/l10n/app_en.arb` and `app_pl.arb`, `test/helpers/team_dialog_helpers.dart`, and the four widget test files (split under 400 LOC: `team_dialog_test.dart`, `team_dialog_states_test.dart`, `team_dialog_from_tab_test.dart`, plus the controller and validator tests).
- The "Done when" item names `lib/**/AGENTS.md`; this repo uses `CLAUDE.md` micro maps, which were updated (`lib/controllers`, `lib/pages`, `lib/domain`, `test`).
