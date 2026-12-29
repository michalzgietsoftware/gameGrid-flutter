# S155 Tournament pages: groups, bracket and knockout generation (admin and public)

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S155

**Depends on:** `2026-12-06_1210-standings-controller-and-data-source.md`, `2026-12-06_1240-public-league-page.md`, `2026-12-29_1132-walkover-result.md`, `2026-12-29_1140-bracket-view-component.md`, `2026-12-29_1145-create-tournament-and-draw-ui.md`

## TLDR

A tournament's league page and its public page show a Groups tab (one table per group with the qualification line and tie marks, then the group matches by time and court) and a Bracket tab (S153, a preview with placeholders until the bracket exists). When every group match is finished the owner sees "Generate bracket"; ties that decide qualification open a dialog where the owner orders those teams first. The Schedule tab lists all matches of the day by time, with the court. Leagues without stages look exactly as today.

## Goal

1. `TournamentViewController`: loads the snapshot (S152) and the matches, ranks the groups (S147), builds the node view data (S148 labels), refreshes on the S41 revision.
2. Tabs by format: `groups_knockout`: Teams, Groups, Bracket, Schedule, Members; `knockout`: Teams, Bracket, Schedule, Members. Public page: the same without Teams editing and Members.
3. Owner or admin actions: "Generate bracket" (after the group stage), tie dialog (`setManualRanks`), "Remove bracket" while no knockout match started.

## Non-goals

- No change to the league Standings tab for `league` (S156 adds the playoff there).
- No link-preview meta change (S68).

## Legacy behaviour reference

S39 standings data, S45 public league page. NEW otherwise.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/controllers/tournament_view_controller.dart` | create | snapshot, ranking, node view data, actions |
| `lib/pages/league/groups_tab.dart` | create | group tables and matches |
| `lib/pages/league/bracket_tab.dart` | create | `BracketView`, generate and remove actions |
| `lib/pages/league/tie_order_dialog.dart` | create | manual order of tied teams |
| `lib/pages/league/league_detail_page.dart`, `lib/pages/public/public_league_page.dart` | change | tabs by format |
| `lib/components/standings_table.dart` | change | qualification line and "equal" mark (optional parameters) |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `test/controllers/tournament_view_controller_test.dart`, `test/pages/league/groups_tab_test.dart`, `test/pages/league/bracket_tab_test.dart`, `test/pages/public/public_tournament_page_test.dart` | create | tests |
| `e2e/` one spec | create | create tournament, draw, play group matches, generate bracket, finish (S48 harness) |
| `lib/pages/CLAUDE.md`, `lib/controllers/CLAUDE.md`, `e2e/README.md` | change | docs rule |

## Service API

Uses S152 `TournamentService`, existing `MatchService` and `StandingsViewService` data.

## Controller API

```dart
class TournamentViewController extends BaseController {
  ValueListenable<TournamentView> get view; // groups (ranked rows, qualified, blocking ties), nodes, readyForBracket
  Future<void> load();
  Future<Result<void>> resolveTie(List<String> orderedTeamIds);
  Future<Result<void>> generateBracket();
  Future<Result<void>> removeBracket();
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `tabGroups` | Groups | Grupy |
| `tabBracket` | Bracket | Drabinka |
| `groupTitle` | Group {name} | Grupa {name} |
| `groupQualifiesHint` | Top {count} go to the knockout | {count} najlepszych awansuje do drabinki |
| `tieEqualMark` | equal | ex aequo |
| `bracketPreviewNote` | Preview: teams appear when the group stage ends. | Podgląd: drużyny pojawią się po zakończeniu fazy grupowej. |
| `generateBracketReady` | All group matches are finished. Generate the bracket. | Wszystkie mecze grupowe są zakończone. Utwórz drabinkę. |
| `tieDialogTitle` | Decide the order | Ustal kolejność |
| `tieDialogBody` | These teams are equal on every rule. Put them in order; the order is shown publicly. | Te drużyny są równe według wszystkich zasad. Ustaw ich kolejność; będzie widoczna publicznie. |
| `removeBracket` | Remove bracket | Usuń drabinkę |
| `removeBracketConfirm` | The knockout matches will be deleted and group results unlocked. Continue? | Mecze fazy pucharowej zostaną usunięte, a wyniki grup odblokowane. Kontynuować? |
| `scheduleCourtColumn` | Court | Boisko |

## Acceptance criteria

- [ ] 15 teams in 4 groups with group results in the fake: four tables, qualification line after place 2, the 3-team group shown with 3 rows.
- [ ] A blocking tie disables "Generate bracket" until the tie dialog is saved; a non-blocking tie shows "equal" only.
- [ ] After generation the Bracket tab shows teams instead of placeholders; results update after the revision refresh; a walkover shows "w.o." in the bracket and the group matches.
- [ ] The Groups tab shows the draw line "Drawn on … by …" (also public).
- [ ] Public page (anon fake) of a public tournament shows Groups and Bracket read-only; no actions; a private tournament shows the existing not-found view.
- [ ] A `league` without stages renders exactly the current tabs (existing league page tests pass unchanged).
- [ ] e2e: a 6-team groups tournament (2 groups of 3, q = 2) runs to the final and the league shows FINISHED.
- [ ] Phone width 360, EN and PL, a11y guideline tests for both tabs.

## Tests to write

- `test/controllers/tournament_view_controller_test.dart`
- `test/pages/league/groups_tab_test.dart`
- `test/pages/league/bracket_tab_test.dart`
- `test/pages/public/public_tournament_page_test.dart`
- one Playwright spec under `e2e/`

## Open questions

- Split this slice into "Groups tab" and "Bracket tab" if the implementation passes 8 files. Default: split at implementation time and record it under Backtrack.

## Done when

- [ ] `flutter analyze` clean, `flutter test` green with the tests above, e2e spec green locally
- [ ] Strings in both ARB files, `flutter gen-l10n` run
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
