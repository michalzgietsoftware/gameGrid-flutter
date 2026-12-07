# S27 Team create / edit dialogs

**Status:** Draft | **Release:** v0.4.0 Teams & Schedule | **ID:** S27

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

- [ ] Name trimmed; empty -> 'Team name is required'; > 100 -> 'Team name cannot exceed 100 characters'.
- [ ] Logo: empty becomes null; otherwise must parse as an absolute `http(s)` URI else 'Logo must be a valid URL'.
- [ ] Edit only sends changed fields; saving with nothing changed just closes.
- [ ] Duplicate-name conflict shows the field error 'Team already exists'; other errors show a banner.
- [ ] Snackbars 'Team added successfully!' / 'Team updated successfully!'.

## Tests to write

- `test/domain/team_validators_test.dart`: boundary table
- `test/controllers/team_form_controller_test.dart`: create, edit-diff, duplicate

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
