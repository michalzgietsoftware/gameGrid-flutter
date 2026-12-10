# S23 Archive and delete league actions

**Status:** Done | **Release:** v0.3.0 Leagues | **ID:** S23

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

- [x] Delete button only for PLANNED and flag `deleteLeague`; archive button only for STARTED/FINISHED and flag `lifecycle`; both stop tap propagation to the card.
- [x] Confirmation texts as in the old dialogs; confirm button disabled while the request runs.
- [x] Success: snackbar `League "<name>" deleted successfully` / archived; list refreshed; failure: error snackbar titled 'Delete Failed' with the mapped message.
- [x] Service refuses to delete non-PLANNED and archive PLANNED even if the UI is bypassed (`Conflict` kinds).

## Tests to write

- `test/controllers/league_actions_controller_test.dart`: delete ok, archive ok, state conflicts, in-flight flag
- `test/pages/dashboard/league_card_actions_test.dart`: visibility matrix, dialog flow

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One commit for this spec only (branch dev, no PRs)

## Backtrack

1. **Rules take a status too (S22 tests unchanged).** The dashboard card holds a `LeagueSummary`, not a `League`. `LeagueRules` gained `canDeleteStatus`, `canArchiveStatus`, `deleteBlockerForStatus` and `archiveBlockerForStatus` (all take a `LeagueStatus`). The `League` methods delegate to them, so the S22 matrix test is unchanged. `test/domain/league_rules_status_test.dart` checks that both forms agree for every status and flag combination.
2. **Controller takes an id and a status, not a `League`.** `LeagueActionsController(LeagueService, LeagueRules)` with `delete(String leagueId, LeagueStatus status)` and `archive(String leagueId, LeagueStatus status)`. Reason: the list row has no `League`. The spec's `delete(League l)` signature is replaced by this.
3. **Controller pre-checks the state only.** A blocker from `LeagueRules` returns `Err(Conflict(kind))` before any call. Flags are not checked there: the page shows the buttons only when the flags allow them.
4. **Duplicate call for a busy id.** Spec: "returns immediately". The result is `Err(Conflict(businessRuleViolation))`, which shows the generic conflict text. An `Ok` would have hidden a skipped call. The page disables the buttons while busy, so this is a guard only.
5. **Service re-reads the status (spec table row 3).** `archive` and `delete` first select `status` for the id and owner. Zero rows is NotFound. Then PLANNED archive and STARTED/FINISHED delete return `Conflict` with no write request. The write also filters on status in the same statement (`status=neq.PLANNED` for archive, `status=eq.PLANNED` for delete), so a concurrent change cannot slip through. A zero-row write is still NotFound, so a race reports NotFound, not Conflict. Owner scoping is kept on both queries. The stub server gained a `queue` of replies for the two requests.
6. **Already archived league.** Not changed: `archive` overwrites `archived_at` as before. The legacy API (API-LEAGUE-ARCHIVE) only refused PLANNED. Archived leagues are hidden from `listMine`, so the UI cannot reach this case.
7. **Action buttons sit outside the card's InkWell.** The card is `Card > Column[InkWell(text), actions row]`, not actions inside the InkWell. Taps on the buttons cannot reach the navigation tap. Verified by a test that tapping an action keeps the router on `/dashboard`.
8. **Delete message.** One string: the question, a blank line, then `deleteLeagueWarning`. `showConfirmDialog` also adds `commonCannotUndo` (destructive), as in the legacy dialog.
9. **Failure feedback.** Delete failure: the error snackbar is `'deleteLeagueFailed'` + newline + the mapped message (via `SnackbarService.showError` from the page, inside the dialog's `onConfirm`). Archive failure: the mapped message alone, no title (the spec gives no archive title). The dialog keeps the inline error in both cases.
10. **Tooltips reuse existing keys.** The delete and archive buttons use `deleteLeagueTitle` and `archiveLeagueTitle` as tooltips (semantics labels). No key was added beyond the nine in the spec table.
11. **Fake enforces the state rules.** `FakeLeagueService.archive` refuses PLANNED and `delete` refuses non-PLANNED with the same Conflict kinds, after the NotFound check, as the Supabase service.
12. **Card text tap.** The InkWell covers only the card text (not the buttons). Enter and Space still open the league from the text.
13. **Roadmap row and Status untouched.** Per the task: Status stays Draft and the roadmap row is not changed.
