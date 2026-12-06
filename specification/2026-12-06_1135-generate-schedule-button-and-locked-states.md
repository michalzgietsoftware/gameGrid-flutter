# S32 Generate-schedule button and locked states

**Status:** Draft | **Release:** v0.4.0 Teams & Schedule | **ID:** S32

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

- [ ] Enabled iff `LeagueRules.canGenerateSchedule(league, teams.length)` and not generating.
- [ ] With 1-3 teams a blue info box shows 'At least 4 teams are required (currently: N/4 teams).'; disabled button title 'At least 4 teams are required (currently: N)'.
- [ ] Success: snackbar 'Schedule generated! (N matches)', inline green message for 5 s, switch to Schedule tab, refresh league (status may change).
- [ ] Failure: inline red message with mapped text.
- [ ] (Optional per open question) confirm dialog when matches already exist.

## Tests to write

- `test/pages/league/teams_tab_schedule_button_test.dart`: 0, 3, 4 teams; non-planned league; busy; success flow

## Open questions

- Old hook `calculateGenerationDisabled` also blocked generation after the first match date had passed ('first match has already occurred') but the visible button never used it. Do we want that rule? Default: no (parity with what users saw).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
