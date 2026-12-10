# S84 Schedule options dialog and service wiring

**Status:** Done | **Release:** v0.4.0 Teams & Schedule | **ID:** S84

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
| `scheduleWindowTooManyMatches` | Not enough room: {maxPerDay, plural, one{up to 1 match fits} other{up to {maxPerDay} matches fit}} per day, but {requiredPerDay} are needed. At least {minDays} playing days are needed; this window has {windowDays}. | Za mało miejsca: w ciągu dnia mieści się {maxPerDay, plural, one{najwyżej 1 mecz} few{najwyżej {maxPerDay} mecze} many{najwyżej {maxPerDay} meczów} other{najwyżej {maxPerDay} meczu}}, a potrzeba {requiredPerDay}. Potrzeba co najmniej {minDays} dni gry, a ten przedział ma {windowDays}. |
| `scheduleWindowStartInPast` | The start date cannot be in the past. | Data początku nie może być w przeszłości. |
| `conflictScheduleWindowInvalid` | The schedule window cannot hold all matches. | Wybrany termin nie mieści wszystkich meczów. |

Reused keys (no new string): `scheduleGenerate` (button), `scheduleGenerating` (busy label), `scheduleGenerated` (success snackbar, S32), and Flutter's `MaterialLocalizations` for Cancel, the date pickers and the time picker.

Weekday chip labels and tooltips come from `intl` (`DateFormat.E` and `DateFormat.EEEE` with the active locale), not from ARB keys. Dates in the preview use `DateFormat.yMMMd(locale)`.

## Acceptance criteria

- [x] Pressing 'Generate schedule' (S32) opens the dialog. No request is sent until the dialog's Generate button is pressed.
- [x] Defaults: `startDay` = league `start_date` if it is today or later, otherwise today; no end date; `{Saturday}`; 18:00; 90 minutes.
- [x] The start date picker cannot select a past day (first selectable day is today). A start date in the past (set by any other route) shows `scheduleWindowStartInPast` and disables Generate.
- [x] Seven weekday `FilterChip`s, Mon..Sun. The last selected chip cannot be deselected.
- [x] Slot dropdown (`DropdownButtonFormField`) with 60, 75, 90, 120 minutes (`scheduleSlotOption`), default 90. A dropdown is used instead of a segmented control so that four options fit a 320 dp screen at text scale 2.0.
- [x] Preview line (`scheduleWindowPreview`) is shown when `plan != null` and updates live when any field changes, including the slot. It is computed from `plan`, not hardcoded.
- [x] An error from S83 is shown inline with its message. For `tooManyMatches` the text shows `maxPerDay`, `requiredPerDay`, `minDays` (minimum playing days needed) and `windowDays` (playing days in the window).
- [x] Generate is disabled while `startInPast`, while `windowError != null` and while generating.
- [x] Generate calls `ScheduleController.generate(leagueId, options)`. On success the dialog closes with the `Result<int>` and the S32 success flow runs unchanged (snackbar with count, inline message, tab switch, league reload). On failure the error is shown inline with the mapped text and the dialog stays open.
- [x] Cancel closes the dialog without any request.
- [x] `SupabaseScheduleService` builds the dates with `assignMatchDates` (S83) using `options.slotMinutes`; `scheduled_at` values are UTC ISO strings; `assignScheduledDates` (S30) is no longer called by the service.
- [x] Preconditions of S31 (team count, finished matches, NotFound) still run first and keep their messages. A window error from the service maps to `Conflict(scheduleWindowInvalid)`.
- [x] No migration and no change to `generate_league_schedule`.
- [x] Layout: the dialog fits a 320 dp wide screen at text scale 2.0 without overflow. Chips wrap. The dropdown, the preview and the error text wrap. Action buttons stay visible (scroll the content, not the actions).
- [x] Accessibility: each chip has a text label and a tooltip with the full weekday name; each date and time field is a button with a label and tooltip; the dropdown has a label; the preview and the error are live regions; tap targets are at least 48 dp.
- [x] EN and PL keys exist in both ARB files; `flutter gen-l10n` run; no hardcoded user-facing strings.
- [x] Any error kind added to `app_error_message.dart` has an EN and PL test.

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

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/controllers/CLAUDE.md`, `lib/services/CLAUDE.md`, `lib/pages/CLAUDE.md`, `lib/components/CLAUDE.md`) and `CLAUDE.md` updated if files or ownership changed
- [x] S31 Backtrack updated for the signature change
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

None at approval (2026-12-08). Recorded during round 1 (model, service, controller, l10n; the dialog and page wiring are round 2):

1. **Window conversion lives in the domain.** `scheduleWindowOf(ScheduleOptions)` is in `lib/domain/schedule/schedule_options_window.dart` (new file, with `test/domain/schedule/schedule_options_window_test.dart`). Building the S83 window in `lib/models/` would make models import domain, which the layering does not allow.
2. **`SupabaseScheduleService` has no `now` parameter.** The dates come from the options, so no clock is used. The league read keeps its place as the first check (NotFound) but selects `id` instead of `start_date`. The `start_date` column is no longer read by the service.
3. **`ScheduleOptions` constructor is not `const`.** The slot check `allowedSlotMinutes.contains` is not a constant expression, so it is an assert in a normal constructor. `copyWith` takes `clearEndDay` because a nullable `endDay` cannot be set to null otherwise. `weekdays` is stored as an unmodifiable copy.
4. **Argument checks in the controller.** `setSlotMinutes` throws `ArgumentError` outside the four values (the spec says "rejects"). `setWeekday` throws `ArgumentError` for a weekday outside 1..7 (the spec is silent). `ScheduleOptionsController` asserts `teamCount >= 2`, since zero or one team gives no matches and S83 throws for zero matches.
5. **Interim page wiring.** `schedule_generate_section.dart` passes `ScheduleOptions(startDay: DateTime.now())` until round 2 replaces it with the dialog. The defaults give an open-ended Saturday schedule from today at 18:00 with 90 minutes (one match per playing day), so the S32 button keeps creating one match per week, starting today instead of the league start date.
6. **`ConflictKind.scheduleWindowInvalid`** was added as listed in the spec. `agent_docs/error-codes.md` now says twelve kinds.
7. **Not changed:** no migration, no change to the RPC, no dialog or page code (round 2).

Recorded during round 2 (dialog, page wiring, tests):

8. **Form split into a second file.** The dialog view is `lib/pages/league/schedule_options_dialog.dart` (dialog, helper, actions); the fields (pickers, chips, dropdown, preview, errors) are `lib/pages/league/schedule_options_form.dart`, to stay under the size gate.
9. **Entry point with a clock.** `showScheduleOptionsDialog(context, {schedule, leagueId, leagueStartDay, teamCount, now = DateTime.now})` creates the `ScheduleOptionsController` and returns `Future<Result<int>?>`. The `now` parameter is a test seam, not in the contract above.
10. **Dialog owns its controller and tracks busy locally.** The dialog disposes `ScheduleOptionsController` in its State (after the close animation), not in the helper. It listens only to its own controller and keeps a local `busy` flag around its `ScheduleController.generate` call, instead of listening to `ScheduleController.isGenerating`. Reason: the success flow switches tabs, which disposes the page that owns the `ScheduleController` while the dialog is still animating out; listening to it then threw "used after being disposed" (found by the flow test).
11. **Dialog pops only on success.** A failure keeps the dialog open with the mapped text (appErrorMessage), so `ScheduleGenerateSection` receives `Ok` or null (cancel). The section takes `valueOrNull` and no longer has its own red failure text or a failure field; the S32 success flow is unchanged.
12. **Section passes the local league start.** `leagueStartDay: league.startDate.toLocal()`, so the dialog's day comes from the device's calendar day, not the UTC day of the stored instant.
13. **Pickers.** Start and end date pickers both use today as the first selectable day and ten years as the last; the initial day is clamped into that range (a start in the past is shown as today in the picker, the error still comes from the controller). Time uses `showTimePicker` with the first-match time as the initial value.
14. **Slot dropdown uses `initialValue`.** The dropdown only changes through its own menu, so an uncontrolled initial value keeps it in step with the controller.
15. **Tests.** `test/pages/league/schedule_options_dialog_test.dart` (12 tests) pumps `ScheduleOptionsDialog` directly with a controller the test holds, to reach invalid states that the UI cannot make (end before start, start in the past). `teams_tab_schedule_button_test.dart` and `teams_tab_schedule_flow_test.dart` now open the dialog first; the failure test checks the dialog's text instead of the section's.
16. **End date picker starts at the start day.** The end date picker's first selectable day is the later of today and the start day (the spec says today for both pickers). A window ending before its start is still shown with `scheduleWindowEndBeforeStart`, not blocked in the picker.
17. **Dialog route semantics.** The dialog is wrapped in a `Semantics` node with `scopesRoute`, `namesRoute` and the title as its label, so screen readers announce it as a named route.
