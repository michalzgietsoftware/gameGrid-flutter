# S32 Generate-schedule button and locked states

**Status:** Done | **Release:** v0.4.0 Teams & Schedule | **ID:** S32

**Depends on:** `2026-12-06_1130-schedule-generation-service-and-controller.md`, `2026-12-06_1105-team-list-tab.md`, `2026-12-06_1045-league-lifecycle-rules-domain.md`

## TLDR

The 'Generate schedule' button on the Teams tab with enabled/disabled logic, info tooltip, inline success/error message, snackbar, and switching to the Schedule tab on success.

## Goal

Parity with the schedule part of TAB-TEAMS.

## Non-goals

- No schedule list (S33).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- TAB-TEAMS (buttons and messages), SCR-LEAGUE (toast + tab switch), e2e `schedule-minimum-teams.spec.ts`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/league/teams_tab.dart` | change | button, tooltip, messages |
| `lib/pages/league/schedule_info_tooltip.dart` | create | 'Circle Method Algorithm' help |
| `lib/pages/league/schedule_generate_section.dart` | create | button, min-teams box, inline messages, generate flow (Backtrack) |
| `lib/pages/league/league_detail_page.dart` | change | owns the ScheduleController, tab switch and reload callback (Backtrack) |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `scheduleGenerate` | Generate schedule | Generuj terminarz |
| `scheduleGenerating` | Generating... | Generowanie... |
| `scheduleMinTeams` | At least 4 teams are required (currently: {count}/4 teams). | Wymagane są co najmniej 4 drużyny (obecnie: {count}/4). |
| `scheduleGenerated` | Schedule generated! ({count} matches) | Terminarz wygenerowany! ({count} meczów) |
| `scheduleInfoTitle` | Circle method | Metoda kołowa |
| `scheduleInfoBody` | Each team plays every other team twice (home and away). Teams rotate in a circle so home/away is balanced across rounds. | Każda drużyna gra z każdą inną dwa razy (dom i wyjazd). Drużyny rotują w kole, aby równomiernie rozkładać mecze u siebie i na wyjeździe. |

## Acceptance criteria

- [x] Enabled iff `LeagueRules.canGenerateSchedule(league, teams.length)` and not generating.
- [x] With 1-3 teams a blue info box shows 'At least 4 teams are required (currently: N/4 teams).'; disabled button title 'At least 4 teams are required (currently: N)'.
- [x] Success: snackbar 'Schedule generated! (N matches)', inline green message for 5 s, switch to Schedule tab, refresh league (status may change).
- [x] Failure: inline red message with mapped text.
- [x] (Optional per open question) confirm dialog when matches already exist: not built, the open question default is no confirm (see Backtrack).

## Tests to write

- `test/pages/league/teams_tab_schedule_button_test.dart`: 0, 3, 4 teams; non-planned league; busy; success flow

## Open questions

- Old hook `calculateGenerationDisabled` also blocked generation after the first match date had passed ('first match has already occurred') but the visible button never used it. Do we want that rule? Default: no (parity with what users saw).

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Deviations from this spec made during implementation (date 2026-12-07):

- No confirm dialog before regenerating (acceptance item 5 and the open question): the default is parity with what users saw, so generation runs straight away, also when matches already exist.
- No 'first match has already occurred' rule (open question): the default is no, so the button does not check match dates.
- The Generate schedule button and its states live in a new file `lib/pages/league/schedule_generate_section.dart` (`ScheduleGenerateSection`), which `TeamsTab` composes. Keeps `teams_tab.dart` under the size gate and keeps the inline timer and messages in one widget.
- The page (`league_detail_page.dart`) creates the `ScheduleController` in State (recreated on league id change, disposed), passes it to `TeamsTab`, and runs the success callback: `context.go` to `?tab=schedule` and `LeagueDetailController.reload()`. The controller has no new API, as the spec says.
- The blocker reason is not drawn twice. The visible text under Add (S26) is the reason on screen; the disabled Generate button repeats it as its tooltip only.
- The disabled Generate button's tooltip uses the `scheduleMinTeams` text (`At least 4 teams are required (currently: N/4 teams).`) instead of a separate `(currently: N)` string, so no extra l10n key was needed.
- The inline success message uses `scheduleGenerated` (same text as the snackbar), not the legacy `Schedule generated successfully. (N meczów)` wording, because the spec table lists only those keys.
- The info dialog's Close button uses Flutter's `MaterialLocalizations.closeButtonLabel` (localised by the framework) instead of a new key.
- The info button is an `IconButton` with the title as its tooltip, and tapping it (or Enter or Space when focused) opens a dialog. It is not tooltip-only. Screen readers read the tooltip as the button's label.
- The inline green message (5 s) sits on the Teams tab. Success switches to the Schedule tab at once, so that tab is off-screen and in practice only the snackbar is seen. The spec asks for both; both are kept.
- If the league reload after a successful generation fails, `LeagueDetailController` clears the league and the whole page shows the error view, although the schedule was generated. This is the existing reload behaviour (S21); not changed here.
- A result for a league the user has left is ignored: the section is keyed by league id, and the callback checks the league id captured at the start of the request (no snackbar, banner or navigation).
- Extra test file `test/pages/league/teams_tab_schedule_flow_test.dart` (route table: snackbar, tab switch, league reload) to keep each test file under the size gate.
- **Failure text moved into the options dialog (S84).** The Generate button now opens the schedule options dialog (S84). The request and its failures happen inside the dialog, which stays open with the mapped error. `ScheduleGenerateSection` no longer draws a red failure text; its success flow (snackbar, 5 s inline message, `onCreated`) is unchanged. The failure test now checks the dialog text. Details: S84 Backtrack, items 10 to 11.
