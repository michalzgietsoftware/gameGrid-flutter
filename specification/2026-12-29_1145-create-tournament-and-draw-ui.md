# S154 Create a tournament and draw the groups

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S154

**Depends on:** `2026-12-06_1035-create-league-form.md`, `2026-12-29_1135-tournament-service-and-models.md`, `2026-12-29_1137-match-rules-in-the-app.md`

## TLDR

The create dialog gets a format choice (League, Tournament with groups, Tournament knockout) and, for tournaments, the day settings (date, first match time, courts, slot length, break, third place match) with a live estimate of the end time. A PLANNED tournament gets a setup section: for groups, the group count (only valid counts), qualifiers per group and best next-placed with the resulting bracket size and byes, seeded teams, "Draw groups" in the database after a dialog that the draw goes to the public log (no manual moves; redraw by the owner is S161), then "Generate schedule"; for knockout only, protected seeds and "Draw seeding", then "Generate bracket". Logic sits in controllers; the pages stay thin.

## Goal

1. Format selector and tournament fields in the create dialog (`CreateLeagueController`).
2. `TournamentSetupController` and the setup section for PLANNED tournaments.
3. Every rule shown before saving comes from the domain (S146, S147, S149); the database repeats the checks (S151).

## Non-goals

- No groups or bracket tabs for running tournaments (S155).
- No playoff for leagues (S156).
- No change of format after the schedule exists (database refuses; the selector is disabled).

## Legacy behaviour reference

SCR-DASHBOARD create dialog (S20) for the shared fields. NEW otherwise.

## Behaviour

- Create dialog: the existing name, season and start date fields stay; "Format" is a segmented control (League default). For tournaments the start date becomes "Tournament day" plus "First match time"; extra fields courts (1 to 8), slot (30 to 180, step 5; suggested 50 for best of 3, 90 for best of 5, changing with the rules unless edited), break (0 to 120, step 5), third place (switch), and the `MatchRulesForm` (S159; default for tournaments: best of 3) with an optional different rule set for the knockout stage. The end time estimate is shown once the team count is known; at creation it shows the estimate for 8 and 16 teams as a hint.
- Setup section (league page, PLANNED tournament, owner or admin):
  - Groups: group count dropdown from `validGroupCounts(teams)`; qualifiers dropdown from `qualificationOptions` with the line "8 teams to the quarterfinals, no byes" or "6 teams, bracket of 8, 2 byes"; no-bye options marked "recommended".
  - Seeded teams: choose up to `g` teams (chips), checked by `validateDrawOptions`.
  - "Draw groups": an alert dialog says the draw is recorded in the public draw log (name, time, options, result, never removable) and freezes the teams; the confirm button is enabled only after the owner ticks the acknowledgement; then `drawGroups` (database, S151). The result is shown as group cards with "Drawn on {date} by {name}"; no manual moves. Redraw by the league owner, with the public log, is S161. Before the draw the owner sees the team count and the resulting sizes.
  - "Generate schedule": `planGroupStage` then `generateGroupSchedule`; shows the estimated end.
  - Knockout only: protected seeds (chips), "Draw seeding" (same log alert dialog), then the preview bracket (S153) and "Generate bracket".
- After the draw the Teams tab hides add and delete for that tournament and shows `conflictTournamentTeamsFrozen` as a hint.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/controllers/create_league_controller.dart` | change | format and tournament settings |
| `lib/controllers/tournament_setup_controller.dart` | create | groups, draw, seeding, schedule and bracket generation |
| `lib/pages/dashboard/` create dialog file | change | format selector and fields |
| `lib/pages/league/tournament_setup_section.dart` | create | setup section |
| `lib/pages/league/drawn_groups_view.dart` | create | drawn group cards with the draw line |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `test/controllers/tournament_setup_controller_test.dart`, `test/controllers/create_league_controller_test.dart`, `test/pages/league/tournament_setup_section_test.dart` | create / change | tests |
| `lib/controllers/CLAUDE.md`, `lib/pages/CLAUDE.md` | change | docs rule |

## Service API

Uses S152 `TournamentService`, `LeagueService.create`.

## Controller API

```dart
class TournamentSetupController extends BaseController {
  TournamentSetupController({required TournamentService tournaments, required TeamService teams});
  ValueListenable<TournamentSetupState> get state;
  void setGroupCount(int g);
  void setQualification(QualificationOption option);
  void toggleSeeded(String teamId);
  Future<Result<void>> drawGroups(); // database; redraw in S161
  Future<Result<int>> generateSchedule();
  void toggleProtected(String teamId);
  Future<Result<void>> drawSeeding(); // database; redraw in S161
  Future<Result<void>> generateBracket(); // knockout format
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `formatLabel` | Format | Format |
| `formatLeague` | League | Liga |
| `formatGroupsKnockout` | Tournament: groups and knockout | Turniej: grupy i drabinka |
| `formatKnockout` | Tournament: knockout | Turniej: drabinka |
| `tournamentDay` | Tournament day | Dzień turnieju |
| `tournamentFirstMatch` | First match | Pierwszy mecz |
| `tournamentCourts` | Courts | Boiska |
| `tournamentSlot` | Match slot (minutes) | Czas na mecz (minuty) |
| `tournamentBreak` | Break before the knockout (minutes) | Przerwa przed drabinką (minuty) |
| `tournamentThirdPlace` | Third place match | Mecz o 3. miejsce |
| `tournamentEstimatedEnd` | Estimated end: {time} | Szacowany koniec: {time} |
| `groupsCount` | Groups | Liczba grup |
| `groupsSizes` | Group sizes: {sizes} | Wielkość grup: {sizes} |
| `qualifiersOption` | {qualified} teams, bracket of {size}, {byes} byes | {qualified} drużyn, drabinka na {size}, wolne losy: {byes} |
| `qualifiersRecommended` | recommended | zalecane |
| `seededTeams` | Seeded teams (one per group) | Drużyny rozstawione (po jednej w grupie) |
| `drawGroups` | Draw groups | Losuj grupy |
| `drawConfirmTitle` | The draw is recorded in the public log | Losowanie trafi do publicznego logu |
| `drawConfirmBody` | The result, your name and the time are saved in the public draw log and cannot be removed. After the draw teams cannot be added or removed. A redraw is possible only before the first match and is also recorded. | Wynik, Twoje imię i nazwisko oraz czas zostaną zapisane w publicznym logu losowań i nie da się ich usunąć. Po losowaniu nie można dodawać ani usuwać drużyn. Ponowne losowanie jest możliwe tylko przed pierwszym meczem i też zostanie zapisane. |
| `drawLogAcknowledge` | I understand that the draw is recorded in the public log | Rozumiem, że losowanie zostanie zapisane w publicznym logu |
| `drawnBy` | Drawn on {date} by {name} | Wylosowano {date}, losował(a): {name} |
| `protectedSeeds` | Protected seeds | Drużyny rozstawione |
| `drawSeeding` | Draw seeding | Losuj rozstawienie |
| `generateBracket` | Generate bracket | Utwórz drabinkę |
| `seededTooMany` | You can seed at most one team per group. | Możesz rozstawić najwyżej jedną drużynę na grupę. |

## Acceptance criteria

- [ ] Creating each format stores the right `format` and first stage settings (controller test with the fake).
- [ ] With 15 teams the group dropdown offers 2 to 5; choosing 4 shows "4, 4, 4, 3"; the qualifier list marks `8, bracket of 8, 0 byes` as recommended.
- [ ] "Draw groups" opens the log alert dialog, whose confirm button is disabled until `drawLogAcknowledge` is ticked; confirming calls the fake once and shows the drawn groups with the draw line; the button is gone afterwards (redraw is S161).
- [ ] Choosing more seeded teams than groups shows `seededTooMany`.
- [ ] After the draw the Teams tab offers no add or delete; a conflict `tournamentTeamsFrozen` from the fake shows its message.
- [ ] Each S152 conflict from the fake shows its message.
- [ ] Viewer and non-member see no setup section (widget test).
- [ ] Phone width 360: no overflow in the dialog and the section; EN and PL.

## Tests to write

- `test/controllers/tournament_setup_controller_test.dart`
- `test/controllers/create_league_controller_test.dart` (extended)
- `test/pages/league/tournament_setup_section_test.dart`

## Open questions

- Show the draw as an animation (cards dealt one by one, from the stored result) for a live event on a projector. Default: no animation in v0.10.0.
- Draw by mistake: decided in S145 Q7 (league owner redraw with a public draw log, S161).

## Done when

- [ ] `flutter analyze` clean, `flutter test` green with the tests above
- [ ] Strings in both ARB files, `flutter gen-l10n` run
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
