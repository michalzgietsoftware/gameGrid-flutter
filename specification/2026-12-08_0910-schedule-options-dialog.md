# S84 Schedule options dialog and service wiring

**Status:** Approved | **Release:** v0.4.0 Teams & Schedule | **ID:** S84

**Depends on:** `2026-12-08_0900-schedule-window-dates-domain.md`, `2026-12-06_1130-schedule-generation-service-and-controller.md`, `2026-12-06_1135-generate-schedule-button-and-locked-states.md`

## TLDR

Pressing 'Generate schedule' (S32) opens a dialog where the owner sets the start day, an optional end day, the playing weekdays, the first-match time and the minutes between matches. A live preview shows the result, or an inline error with the minimum number of playing days when the window cannot hold all matches. `ScheduleService.generate` takes the options, builds the dates with S83 and sends them as UTC to the unchanged RPC `generate_league_schedule`. The success flow of S32 is kept.

## Goal

Let the owner choose when the league is played, so that a 30-team league (870 matches) can be scheduled in a period they pick, and make an impossible window visible before the request is sent.

## Non-goals

- No change to the SQL function or to any migration (the RPC is reused as it is).
- No free-form slot length: only the four values 60, 75, 90 and 120 minutes.
- No regeneration warning beyond the dialog itself (decided: none).
- No time zone picker (device local time, decided).
- No change to the 4..30 team rule or to the finished-match rule of S31.

## Legacy behaviour reference

NEW scope for the dialog (the legacy app had no options). Reference for the parity rules kept here:

- API-SCHEDULE-GENERATE, TAB-TEAMS (button and messages), RULE-SCHEDULE, Q-04 (one match per week, replaced by the options in S83).
- `reference-code/services/schedule.service.ts`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/schedule_options.dart` | create | `ScheduleOptions` value class: `startDay`, `endDay?`, `weekdays`, `firstMatchHour`, `firstMatchMinute`, `slotMinutes` (default 90; allowed `{60, 75, 90, 120}`); immutable, `==`, `copyWith`. No JSON: the options are not stored. |
| `lib/services/schedule_service.dart` | change | `generate(leagueId, {required options})` (signature change, see Design notes) |
| `lib/services/supabase/supabase_schedule_service.dart` | change | build the window (S83) with `options.slotMinutes`, map to UTC ISO for the RPC, map `ScheduleWindowError` to `Conflict(scheduleWindowInvalid)` |
| `lib/controllers/schedule_controller.dart` | change | `generate(leagueId, options)` |
| `lib/controllers/schedule_options_controller.dart` | create | dialog state: options, past-start check, S83 error and plan, `canGenerate` |
| `lib/pages/league/schedule_options_dialog.dart` | create | dialog view (thin): pickers, weekday chips, slot dropdown, preview, error, buttons |
| `lib/pages/league/schedule_generate_section.dart` | change | the Generate button opens the dialog; the S32 success flow runs on the returned result |
| `lib/components/app_error_message.dart` | change | map `Conflict(scheduleWindowInvalid)` to its l10n key |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below, then `flutter gen-l10n` |
| `test/fakes/fake_schedule_service.dart` | change | records the options it received |

## Service API

```dart
abstract class ScheduleService {
  Future<Result<int>> generate(String leagueId, {required ScheduleOptions options}); // matches created
}
```

Implementation order (Supabase): (1) read the league (NotFound as in S31), (2) team ids ordered by id, 4..30 teams (`Conflict(notEnoughTeams|tooManyTeams)`), (3) no FINISHED match (`Conflict(scheduleAlreadyStarted)`), (4) `validateScheduleWindow(n*(n-1), window)` where `window` is built from `options` (including `slotMinutes`); an error returns `Conflict(scheduleWindowInvalid)`, (5) `assignMatchDates` and `scheduled_at = date.toUtc().toIso8601String()`, (6) RPC `generate_league_schedule` as in S31.

The league `start_date` is no longer read by the service. It is only a default for the dialog.

## Controller API

```dart
class ScheduleController extends ChangeNotifier {
  // S31 members unchanged, except:
  Future<Result<int>> generate(String leagueId, ScheduleOptions options);
}

class ScheduleOptionsController extends ChangeNotifier {
  ScheduleOptionsController({
    required DateTime Function() now,
    required DateTime? leagueStartDay,  // league start_date, may be null
    required int teamCount,             // matches = teamCount * (teamCount - 1)
  });
  ScheduleOptions get options;
  ScheduleWindow get window;            // S83 window built from options
  bool get startInPast;                 // startDay before today (local)
  ScheduleWindowError? get windowError; // S83 validation, null when valid
  ScheduleWindowPlan? get plan;         // null when windowError != null
  bool get canGenerate;                 // !startInPast && windowError == null (view adds !generating)
  void setStartDay(DateTime day);
  void setEndDay(DateTime? day);        // null = open end
  void setWeekday(int weekday, {required bool selected}); // the last selected weekday cannot be removed
  void setFirstMatch(int hour, int minute);
  void setSlotMinutes(int minutes);     // must be one of ScheduleOptions.allowedSlotMinutes
}
```

`ScheduleOptions.allowedSlotMinutes` is `[60, 75, 90, 120]`; the default is 90.

Defaults: `startDay` = league `start_date` when it is today or later, otherwise today (local). `endDay` null. `weekdays` `{DateTime.saturday}`. First match 18:00. `slotMinutes` 90.

The controller never produces an empty weekday set through the setters. `ScheduleWindowNoWeekdays` from S83 is still handled by the view for a caller that builds an empty set directly.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`. Plural forms use ICU `plural` (EN: one/other; PL: one/few/many/other).

| Key | EN | PL |
|---|---|---|
| `scheduleOptionsTitle` | Schedule options | Opcje terminarza |
| `scheduleStartDate` | Start date | Data początku |
| `scheduleEndDate` | End date (optional) | Data końca (opcjonalnie) |
| `scheduleEndDateOpen` | No end date (open) | Bez daty końca (otwarty) |
| `scheduleEndDateClear` | Clear end date | Usuń datę końca |
| `scheduleWeekdays` | Playing days | Dni gry |
| `scheduleFirstMatchTime` | First match time | Godzina pierwszego meczu |
| `scheduleSlotMinutes` | Minutes between matches | Minut między meczami |
| `scheduleSlotOption` | {minutes} min | {minutes} min |
| `scheduleWindowPreview` | {matches, plural, one{1 match} other{{matches} matches}} on {days, plural, one{1 day} other{{days} days}}, up to {perDay} per day, {first} - {last} | {matches, plural, one{1 mecz} few{{matches} mecze} many{{matches} meczów} other{{matches} meczu}} w {days, plural, one{1 dniu gry} few{{days} dniach gry} many{{days} dniach gry} other{{days} dnia gry}}, najwięcej {perDay} dziennie, {first} - {last} |
| `scheduleWindowNoWeekdays` | Select at least one playing day. | Wybierz co najmniej jeden dzień gry. |
| `scheduleWindowEndBeforeStart` | The end date is before the start date. | Data końca jest wcześniejsza niż data początku. |
| `scheduleWindowNoCandidateDays` | None of the selected playing days falls within these dates. | Żaden z wybranych dni gry nie przypada w tym przedziale dat. |
| `scheduleWindowSlotDoesNotFit` | The first match is too late for one match to fit on a day. | Pierwszy mecz zaczyna się zbyt późno, żeby w ciągu doby zmieścił się choćby jeden mecz. |
| `scheduleWindowTooManyMatches` | Not enough room: up to {maxPerDay} matches fit per day, but {requiredPerDay} are needed. At least {minDays} playing days are needed; this window has {windowDays}. | Za mało miejsca: w ciągu dnia mieści się najwyżej {maxPerDay} meczów, a potrzeba {requiredPerDay}. Potrzeba co najmniej {minDays} dni gry, a ten przedział ma {windowDays}. |
| `scheduleWindowStartInPast` | The start date cannot be in the past. | Data początku nie może być w przeszłości. |
| `conflictScheduleWindowInvalid` | The schedule window cannot hold all matches. | Wybrany termin nie mieści wszystkich meczów. |

Reused keys (no new string): `scheduleGenerate` (button), `scheduleGenerating` (busy label), `scheduleGenerated` (success snackbar, S32), and Flutter's `MaterialLocalizations` for Cancel, the date pickers and the time picker.

Weekday chip labels and tooltips come from `intl` (`DateFormat.E` and `DateFormat.EEEE` with the active locale), not from ARB keys. Dates in the preview use `DateFormat.yMMMd(locale)`.

## Acceptance criteria

- [ ] Pressing 'Generate schedule' (S32) opens the dialog. No request is sent until the dialog's Generate button is pressed.
- [ ] Defaults: `startDay` = league `start_date` if it is today or later, otherwise today; no end date; `{Saturday}`; 18:00; 90 minutes.
- [ ] The start date picker cannot select a past day (first selectable day is today). A start date in the past (set by any other route) shows `scheduleWindowStartInPast` and disables Generate.
- [ ] Seven weekday `FilterChip`s, Mon..Sun. The last selected chip cannot be deselected.
- [ ] Slot dropdown (`DropdownButtonFormField`) with 60, 75, 90, 120 minutes (`scheduleSlotOption`), default 90. A dropdown is used instead of a segmented control so that four options fit a 320 dp screen at text scale 2.0.
- [ ] Preview line (`scheduleWindowPreview`) is shown when `plan != null` and updates live when any field changes, including the slot. It is computed from `plan`, not hardcoded.
- [ ] An error from S83 is shown inline with its message. For `tooManyMatches` the text shows `maxPerDay`, `requiredPerDay`, `minDays` (minimum playing days needed) and `windowDays` (playing days in the window).
- [ ] Generate is disabled while `startInPast`, while `windowError != null` and while generating.
- [ ] Generate calls `ScheduleController.generate(leagueId, options)`. On success the dialog closes with the `Result<int>` and the S32 success flow runs unchanged (snackbar with count, inline message, tab switch, league reload). On failure the error is shown inline with the mapped text and the dialog stays open.
- [ ] Cancel closes the dialog without any request.
- [ ] `SupabaseScheduleService` builds the dates with `assignMatchDates` (S83) using `options.slotMinutes`; `scheduled_at` values are UTC ISO strings; `assignScheduledDates` (S30) is no longer called by the service.
- [ ] Preconditions of S31 (team count, finished matches, NotFound) still run first and keep their messages. A window error from the service maps to `Conflict(scheduleWindowInvalid)`.
- [ ] No migration and no change to `generate_league_schedule`.
- [ ] Layout: the dialog fits a 320 dp wide screen at text scale 2.0 without overflow. Chips wrap. The dropdown, the preview and the error text wrap. Action buttons stay visible (scroll the content, not the actions).
- [ ] Accessibility: each chip has a text label and a tooltip with the full weekday name; each date and time field is a button with a label and tooltip; the dropdown has a label; the preview and the error are live regions; tap targets are at least 48 dp.
- [ ] EN and PL keys exist in both ARB files; `flutter gen-l10n` run; no hardcoded user-facing strings.
- [ ] Any error kind added to `app_error_message.dart` has an EN and PL test.

## Tests to write

- `test/models/schedule_options_test.dart`: equality, `copyWith`, default slot 90, asserts on hour, minute and slot not in `{60, 75, 90, 120}`.
- `test/controllers/schedule_options_controller_test.dart`: defaults (future, past and null league start), `startInPast`, `canGenerate`, `windowError` and `plan` mapping, last weekday not removable, `setSlotMinutes` rejects values outside the four. Numbers: 870 matches, 2027-01-02 .. 2027-06-30 gives `tooManyMatches(17, 4, 218, 52)` at 90 minutes and `tooManyMatches(17, 6, 145, 52)` at 60; 870 matches, 2027-01-02 .. 2028-12-31 is valid at 60 minutes (peak 5) and `tooManyMatches(5, 4, 218, 210)` at 90.
- `test/controllers/schedule_controller_test.dart` (update): `generate` passes the options to the service; busy flag; conflict mapping.
- `test/services/supabase_schedule_service_test.dart` (update): payload has UTC ISO `scheduled_at` built from the window and `slotMinutes`; window error -> `Conflict(scheduleWindowInvalid)`; S31 preconditions run first.
- `test/components/app_error_message_test.dart` (update): `scheduleWindowInvalid` in EN and PL.
- `test/pages/league/schedule_options_dialog_test.dart`: renders EN and PL; no overflow at 320 dp and text scale 2.0; chips have labels and tooltips; slot dropdown offers 60, 75, 90, 120 with 90 selected; preview changes when the slot changes; Generate disabled while invalid; success pops with the result; failure stays open with the message; Cancel sends no request.
- `test/pages/league/teams_tab_schedule_flow_test.dart` (update): Generate opens the dialog; a successful run keeps the S32 snackbar, tab switch and reload.

## Open questions

- **Default slot length: resolved.** 90 minutes, with 60, 75, 90 and 120 offered (owner decision 2026-12-08). Capacity per day at 18:00 is 6, 4, 4 and 3.
- **Regeneration warning: resolved, none.** The dialog is the only step; no extra confirmation when matches already exist (decided 2026-12-08).
- **Time zone: resolved.** Device local time, converted to UTC for the RPC. Recorded as a deviation from Q-04 in S83 Backtrack (decided 2026-12-08).
- **Playing days in messages: resolved.** The error and preview text count playing days (days whose weekday is selected), not calendar days.
- **Implementation split: resolved.** This spec stays one slice. The orchestrator splits the implementation into two generator rounds if needed (model, service, controller and l10n first; then dialog and S32 wiring).
- **Past start in the service (still open).** The service does not check the past (no clock in the RPC path). The dialog is the only check. Default: as stated, unless the owner decides otherwise.

## Design notes

- **Signature change.** `ScheduleService.generate` and `ScheduleController.generate` change (S31 is Done). The S31 Backtrack gets an entry in the same commit as this spec's implementation.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/controllers/CLAUDE.md`, `lib/services/CLAUDE.md`, `lib/pages/CLAUDE.md`, `lib/components/CLAUDE.md`) and `CLAUDE.md` updated if files or ownership changed
- [ ] S31 Backtrack updated for the signature change
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

None at approval (2026-12-08).
