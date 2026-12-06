# S23 Archive and delete league actions

**Status:** Draft | **Release:** v0.3.0 Leagues | **ID:** S23

**Depends on:** `2026-12-06_1030-dashboard-league-list-by-status.md`, `2026-12-06_1045-league-lifecycle-rules-domain.md`, `2026-12-06_0930-feedback-components.md`

## TLDR

Delete (PLANNED only) and Archive (STARTED/FINISHED only) icon actions on the league card with confirmation dialogs, success/error snackbars and list refresh.

## Goal

Parity with DLG-DELETE-LEAGUE, DLG-ARCHIVE-LEAGUE and the card actions.

## Non-goals

- No restore/undo, no archived list.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- DLG-DELETE-LEAGUE, DLG-ARCHIVE-LEAGUE, API-LEAGUE-DELETE (cascade deletes teams and matches), API-LEAGUE-ARCHIVE, e2e `delete-league.spec.ts`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/dashboard/league_card.dart` | change | action buttons from `LeagueRules` |
| `lib/controllers/league_actions_controller.dart` | create | `deleteLeague`, `archiveLeague` with per-id in-flight tracking |
| `lib/services/supabase/supabase_league_service.dart` | change | `archive` and `delete` re-read the league status and return `Conflict` kinds before writing |

## Service API

None in this spec.

## Controller API

```dart
class LeagueActionsController extends ChangeNotifier {
  Set<String> get busyIds;
  Future<Result<void>> delete(League l); Future<Result<void>> archive(League l);
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `deleteLeagueTitle` | Delete league | Usuń ligę |
| `deleteLeagueQuestion` | Are you sure you want to delete league "{name}"? | Czy na pewno usunąć ligę "{name}"? |
| `deleteLeagueWarning` | All associated data (teams, matches, results) will be permanently deleted. | Wszystkie powiązane dane (drużyny, mecze, wyniki) zostaną trwale usunięte. |
| `deleteLeagueDone` | League "{name}" deleted successfully | Liga "{name}" została usunięta |
| `deleteLeagueFailed` | Delete Failed | Nie udało się usunąć |
| `archiveLeagueTitle` | Archive League | Archiwizuj ligę |
| `archiveLeagueBody` | Archiving hides the league from your dashboard but keeps all teams, matches and results. | Archiwizacja ukrywa ligę w panelu, ale zachowuje drużyny, mecze i wyniki. |
| `archiveLeagueDone` | League "{name}" archived | Liga "{name}" została zarchiwizowana |
| `commonArchive` | Archive | Archiwizuj |

## Acceptance criteria

- [ ] Delete button only for PLANNED and flag `deleteLeague`; archive button only for STARTED/FINISHED and flag `lifecycle`; both stop tap propagation to the card.
- [ ] Confirmation texts as in the old dialogs; confirm button disabled while the request runs.
- [ ] Success: snackbar `League "<name>" deleted successfully` / archived; list refreshed; failure: error snackbar titled 'Delete Failed' with the mapped message.
- [ ] Service refuses to delete non-PLANNED and archive PLANNED even if the UI is bypassed (`Conflict` kinds).

## Tests to write

- `test/controllers/league_actions_controller_test.dart`: delete ok, archive ok, state conflicts, in-flight flag
- `test/pages/dashboard/league_card_actions_test.dart`: visibility matrix, dialog flow

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
