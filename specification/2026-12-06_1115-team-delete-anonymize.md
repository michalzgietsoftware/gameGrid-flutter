# S28 Delete team action

**Status:** Done (hard delete per owner decision 2026-12-08, see Backtrack) | **Release:** v0.4.0 Teams & Schedule | **ID:** S28

**Depends on:** `2026-12-06_1105-team-list-tab.md`, `2026-12-06_0930-feedback-components.md`

## TLDR

Delete button -> confirm dialog -> hard delete team (SQL DELETE, only while the league can change teams), snackbar, list refresh.

## Goal

Parity with DLG-DELETE-TEAM.

## Non-goals

- No restore. (The original "no hard delete" non-goal is superseded by the 2026-12-08 owner decision, see Backtrack.)
- S26 seam: this spec must replace the no-op `onAdd` / `onEdit` / `onDelete` callbacks that `LeagueDetailPage` passes to `TeamsTab` (`lib/pages/league/teams_tab.dart`), wiring the real dialog or action.


## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DLG-DELETE-TEAM, API-TEAM-DELETE, Q-08, Q-09.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/league/teams_tab.dart` | change | delete wiring |
| `lib/controllers/teams_controller.dart` | change | `remove` uses `delete` |
| `lib/pages/league/delete_team_dialog.dart` | create | `showDeleteTeamDialog` (confirm flow, success snackbar) |
| `lib/pages/league/league_detail_page.dart` | change | `onDelete` wired to the dialog (seam removed) |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `teamDeleteTitle` | Delete team | Usuń drużynę |
| `teamDeleteQuestion` | Are you sure you want to delete team "{name}"? | Czy na pewno usunąć drużynę "{name}"? |
| `teamDeleteNote` | The team will be permanently deleted. | Drużyna zostanie trwale usunięta. |
| `teamDeleted` | Team deleted successfully! | Drużyna usunięta! |

## Acceptance criteria

- [x] Dialog text: 'The team will be permanently deleted.' (2026-12-08)
- [x] After deletion the team is gone from the list (SQL DELETE, 2026-12-08; was the anonymised name `[Deleted Team] <name>` before).
- [x] A `Conflict(leagueStateForbidsTeamChange)` is shown as a friendly message, not a generic error (fixes Q-09).

## Tests to write

- `test/controllers/teams_controller_delete_test.dart`: delete call, frozen league refused
- `test/pages/league/delete_team_dialog_test.dart`: name and note, cancel, confirm (snackbar, team gone), frozen message, in-flight dismissal blocked, 320 dp EN and PL

## Open questions

- Decided (owner, 2026-12-07): anonymised teams COUNT as in the old app. Superseded 2026-12-08: teams are hard-deleted, so there are no anonymised teams to count (see Backtrack).

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

- **Open question decided (owner, 2026-12-07).** Anonymised teams COUNT as in the old app: towards the 4-team schedule minimum and in standings; no filtering. Recorded here; no `hitl-todo.md` entry. Affects S31 (schedule minimum) and S38 (standings).
- **Extra file.** `lib/pages/league/delete_team_dialog.dart` (`showDeleteTeamDialog`) holds the confirm flow so it is testable apart from the tab. Not in the spec's file table; added to it above.
- **In-flight guard in `TeamsController.remove`.** A second remove for a team whose request is in flight returns `Conflict(businessRuleViolation)` without a service call (same pattern as `LeagueActionsController`, S23). Not in the spec's controller contract (none was listed); the spec asked for a double-call guard.
- **Error shown inline only.** A failure (for example `Conflict(leagueStateForbidsTeamChange)`) keeps the confirm dialog open with the friendly message inline, through the shared confirm dialog (S07). S23 also shows an error snackbar; not added here, since the message would be shown twice.
- **Extra "cannot be undone" line.** The shared confirm dialog adds `commonCannotUndo` when `destructive` is set (the S23 styling the spec asks for). The spec's dialog text (the note) is shown unchanged; the extra line is present. The operation has no restore, so the line is accurate.
- **Old no-op test replaced.** `test/pages/league/team_dialog_from_tab_test.dart` asserted that Delete does nothing (S27 seam). It now asserts the real confirm and anonymise flow.
- **Owner decision (2026-12-08): hard delete instead of anonymise.** Teams are really deleted (SQL DELETE). `TeamService.anonymizeDelete` is replaced by `TeamService.delete(team)`; the fake removes the team from its list. `SupabaseTeamService.deletedPrefix` is removed. A team can only be removed while teams are editable (league PLANNED): the page offers Delete only when `LeagueRules.canModifyTeams`, and a frozen league is refused by the controller path as before. The DELETE is allowed by RLS policy `teams_delete` (league owner). The matches FK has no ON DELETE action, so a team with matches cannot be deleted; the database raises 23503, which `error_mapper.dart` leaves as `Unknown` (no `Conflict` mapping was added). Tests: `test/services/supabase_team_service_test.dart` asserts a DELETE on `/rest/v1/teams?id=eq.<id>` and the 23503 mapping.
- **Dialog note text changed.** `teamDeleteNote` now reads "The team will be permanently deleted." (PL: "Drużyna zostanie trwale usunięta."). The acceptance criterion above is updated to match.
