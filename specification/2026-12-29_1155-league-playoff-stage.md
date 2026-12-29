# S156 League playoff: a league moves into a knockout stage

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S156

**Depends on:** `2026-12-08_0900-schedule-window-dates-domain.md`, `2026-12-29_1150-tournament-groups-and-bracket-pages.md`, `2026-12-29_1152-playoff-auto-generation-in-db.md`

## TLDR

Owner requirement 2026-12-29: a league can turn into a tournament. The owner or an admin adds a playoff at any time before archive, also to a FINISHED league: the number of qualifiers (2 to 16), the third place match, one date per round and the checkbox "Generate the playoff automatically when the regular season ends". With the checkbox the database creates the bracket right after the last regular match (S157); without it, or after a tie that blocks qualification, the owner does it with one button after the tie dialog. Regular season and playoff stay on one link: tabs Table and Playoff on the league page and on the public page (S145 section 8).

## Goal

1. "Add playoff" on the league page (owner, admin) with a dialog, for PLANNED, STARTED and FINISHED (not archived) leagues; "Remove playoff" until a playoff match has started. On a FINISHED league the dialog says the league reopens and the bracket is created at once.
2. Round dates: default one week apart after the last regular match date, on the S83 window weekday; the owner can change each date.
3. After the last regular match without automatic generation, or with a blocking tie: a notice "Regular season over" and "Generate playoff bracket" (calls the S157 function); match times of a round = its date at the time of the league's usual first slot (S83 window), courts empty.
4. Tabs: with a playoff, Standings is renamed Table (regular season, frozen once the bracket exists, with the playoff line and the blocking ties) and a Playoff tab shows the bracket (S153). The Playoff tab opens by default once the bracket exists; the same on the public page. Schedule lists both, playoff matches labelled.
5. Dashboard card: a "Playoff" badge while the playoff runs.

## Non-goals

- No database logic (S151, S157).
- No best-of-series (best of 3 matches per pairing); one match per pairing.
- No group stage inside a league.

## Legacy behaviour reference

NEW (owner request 2026-12-29). Uses S151 `configure_stage(kind = knockout)` on a `league` and the playoff branch of `generate_bracket`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/controllers/playoff_controller.dart` | create | add, edit, remove, generate |
| `lib/pages/league/playoff_dialog.dart` | create | settings dialog |
| `lib/pages/league/playoff_notice.dart` | create | "Regular season over" notice and action |
| `lib/pages/league/standings_tab.dart`, `lib/pages/league/league_detail_page.dart`, `lib/pages/public/public_league_page.dart` | change | playoff line, Bracket tab when a playoff exists |
| `lib/domain/tournament/playoff_dates.dart` | create | default round dates from the S83 window |
| `lib/pages/dashboard/` league card | change | Playoff badge |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `test/controllers/playoff_controller_test.dart`, `test/domain/tournament/playoff_dates_test.dart`, `test/pages/league/playoff_dialog_test.dart` | create | tests |
| `lib/pages/CLAUDE.md`, `lib/controllers/CLAUDE.md`, `lib/domain/CLAUDE.md` | change | docs rule |

## Service API

Uses S152 `TournamentService.configureStage`, `removeStage`, `generateBracket`, `setManualRanks`.

## Controller API

```dart
class PlayoffController extends BaseController {
  ValueListenable<PlayoffState> get state; // settings, canAdd, canRemove, readyForBracket, blockingTies
  Future<Result<void>> save(PlayoffSettings settings); // qualifiers, thirdPlace, roundDates
  Future<Result<void>> remove();
  Future<Result<void>> generateBracket();
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `playoffAdd` | Add playoff | Dodaj fazę play-off |
| `playoffRemove` | Remove playoff | Usuń fazę play-off |
| `playoffQualifiers` | Teams in the playoff | Drużyny w play-off |
| `playoffBracketInfo` | Bracket of {size}, {byes} byes | Drabinka na {size}, wolne losy: {byes} |
| `playoffRoundDate` | {round}: date | {round}: data |
| `playoffLine` | Playoff places | Miejsca premiowane awansem do play-off |
| `playoffSeasonOver` | The regular season is over. Generate the playoff bracket. | Sezon zasadniczy się zakończył. Utwórz drabinkę play-off. |
| `playoffTieBlocks` | The regular season is over. Decide the order of the tied teams to create the playoff. | Sezon zasadniczy się zakończył. Ustal kolejność drużyn z równym bilansem, aby utworzyć play-off. |
| `playoffAutoGenerate` | Generate the playoff automatically when the regular season ends | Utwórz play-off automatycznie po zakończeniu sezonu zasadniczego |
| `playoffReopenNote` | The league is finished. Adding a playoff reopens it and creates the bracket now. | Liga jest zakończona. Dodanie play-off wznowi ją i od razu utworzy drabinkę. |
| `tabTable` | Table | Tabela |
| `tabPlayoff` | Playoff | Play-off |
| `playoffBadge` | Playoff | Play-off |

## Acceptance criteria

- [ ] "Add playoff" is visible to owner and admin of a PLANNED, STARTED or FINISHED league; hidden for a viewer and for an archived league; on a FINISHED league the dialog shows `playoffReopenNote`.
- [ ] 10-team league, 6 qualifiers: dialog shows "Bracket of 8, 2 byes"; default round dates are 7 days apart on the window weekday after the last regular match.
- [ ] Without automatic generation: after the last regular match the league stays STARTED, the notice shows, and generating the bracket creates the quarterfinals 3 vs 6 and 4 vs 5 with seeds 1 and 2 waiting in the semifinals.
- [ ] With automatic generation (fake returns a generated bracket): the page opens on the Playoff tab and the Table tab still shows the final regular season table.
- [ ] A tie on places 6 and 7 shows `playoffTieBlocks`; saving the tie dialog generates the bracket.
- [ ] The league finishes after the playoff final (and third place match if enabled).
- [ ] Public page of a public league with a playoff shows the Bracket tab.
- [ ] EN and PL, phone width 360.

## Tests to write

- `test/controllers/playoff_controller_test.dart`
- `test/domain/tournament/playoff_dates_test.dart`
- `test/pages/league/playoff_dialog_test.dart`

## Open questions

- Playoff as best of 3 matches per pairing (common in league playoffs). Default: one match; Backlog.

## Done when

- [ ] `flutter analyze` clean, `flutter test` green with the tests above
- [ ] Strings in both ARB files, `flutter gen-l10n` run
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
