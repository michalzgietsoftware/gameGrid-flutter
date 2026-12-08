# S83 Schedule window: configurable dates and weekdays (pure Dart)

**Status:** Done | **Release:** v0.4.0 Teams & Schedule | **ID:** S83

**Depends on:** `2026-12-06_1125-schedule-generator-domain.md`

## TLDR

Add a pure-Dart schedule window in `lib/domain/schedule/`. The owner gives a start day, an optional end day (empty = open), the playing weekdays, the first-match time and the minutes between matches (slot). `assignMatchDates` spreads the S30 match order over the candidate days, and a typed validation says when the window cannot hold all matches. The legacy one-match-per-week rule (Q-04) stays in `assignScheduledDates` (S30) for parity tests only. No Flutter, no Supabase, no clock.

## Goal

Make the time span of a league configurable. A 30-team league has 870 matches; at one match per week it would run for about 16.7 years. The window lets the owner play it in a realistic period.

## Non-goals

- No UI and no service or RPC change (S84).
- No change to pairings or to the match order (S30 stays as it is).
- No check that the start day is in the past. The domain has no clock; the dialog checks it against `now` (S84).
- No time zone handling beyond the device's local civil time (decided, see Design notes).
- No removal of `assignScheduledDates`; S30 keeps it and its tests.

## Legacy behaviour reference

NEW scope (owner decision 2026-12-08). The legacy rule is the reference for the default only.

- RULE-DATES, RULE-SCHEDULE, Q-04 (one match per week), `reference-code/services/matchScheduler.service.ts`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/schedule/schedule_window.dart` | create | `ScheduleWindow`, `ScheduleWindowError` (sealed), `ScheduleWindowPlan`, `validateScheduleWindow`, `planScheduleWindow`, `assignMatchDates` |
| `lib/domain/CLAUDE.md` | change | file map entry for `schedule_window.dart` |
| `test/domain/schedule/schedule_window_test.dart` | create | tests listed below |

## Service API

None (pure domain).

## Controller API

None.

## Design notes

Domain API (pure Dart, no Flutter imports):

```dart
class ScheduleWindow {
  const ScheduleWindow({
    required this.startDay,
    this.endDay,                              // inclusive; null = open end
    this.weekdays = const {DateTime.saturday},
    this.firstMatchHour = 18,                 // local civil time, 0..23
    this.firstMatchMinute = 0,                // 0..59
    this.slotMinutes = 90,                    // minutes between match starts, >= 1
  });
  final DateTime startDay;   // only the calendar day is used
  final DateTime? endDay;    // only the calendar day is used
  final Set<int> weekdays;   // DateTime.monday..DateTime.sunday, non-empty
  final int firstMatchHour;
  final int firstMatchMinute;
  final int slotMinutes;
}

sealed class ScheduleWindowError {
  const ScheduleWindowError();
}
final class ScheduleWindowNoWeekdays extends ScheduleWindowError {}
final class ScheduleWindowEndBeforeStart extends ScheduleWindowError {}
final class ScheduleWindowNoCandidateDays extends ScheduleWindowError {}
final class ScheduleWindowSlotDoesNotFit extends ScheduleWindowError {}
final class ScheduleWindowTooManyMatches extends ScheduleWindowError {
  const ScheduleWindowTooManyMatches({
    required this.requiredPerDay,    // ceil(matchCount / candidateDays)
    required this.maxPerDay,         // capacity per day (see below)
    required this.minimumDaysNeeded, // ceil(matchCount / maxPerDay), playing days
    required this.candidateDays,     // playing days in the window
  });
}

class ScheduleWindowPlan {
  const ScheduleWindowPlan({
    required this.matchCount,
    required this.dayCount,   // playing days used
    required this.maxPerDay,  // peak matches on one day in this plan
    required this.firstDate,  // local start instant of the first match
    required this.lastDate,   // local start instant of the last match
  });
}

/// Null when valid. Throws ArgumentError when matchCount < 1.
ScheduleWindowError? validateScheduleWindow(int matchCount, ScheduleWindow window);

/// Preview summary. Throws StateError when validateScheduleWindow would return an error.
ScheduleWindowPlan planScheduleWindow(int matchCount, ScheduleWindow window);

/// Local start instants in match order (S30 order). Same preconditions as planScheduleWindow.
List<DateTime> assignMatchDates(int matchCount, ScheduleWindow window);
```

Field names of `ScheduleWindowTooManyMatches.maxPerDay` (capacity) and `ScheduleWindowPlan.maxPerDay` (peak) mean different things. The doc comments must say which one is which.

Algorithm:

- Candidate days: every calendar day from `startDay` to `endDay` (inclusive) whose weekday is in `weekdays`, in date order. Closed window: `D = candidates.length`. Open window: the candidates are generated on demand, from `startDay`, with no limit.
- Capacity per day: `capacity = (24*60 - (firstMatchHour*60 + firstMatchMinute)) ~/ slotMinutes`. The k-th match of a day (k = 0, 1, ...) starts at `firstMatch + k*slotMinutes`. No match runs past midnight. With the default first match 18:00 the capacity is `360 ~/ slotMinutes`: 4 at 90 minutes (18:00, 19:30, 21:00, 22:30).
- Closed window: match `i` (0-based, S30 order) goes to candidate index `(i * D) ~/ M`. This spreads the matches evenly. Fewer matches than days skips days evenly. More matches than days puts several on a day; the peak is `ceil(M / D)`.
- Open window: match `i` goes to the i-th candidate day, one match per day.
- Validation order: `noWeekdays` (empty set), `endBeforeStart`, `noCandidateDays` (closed window with `D == 0`), `slotDoesNotFit` (capacity < 1), `tooManyMatches` (closed window with `ceil(M/D) > capacity`).
- `slotDoesNotFit` and the fields `candidateDays` and `minimumDaysNeeded` are not in the owner's sketch. They are added here so that the dialog can show the messages in S84.

Slot length: the default is 90 minutes (owner decision 2026-12-08). S84 offers 60, 75, 90 and 120. Capacity at 18:00 for each: 6, 4, 4, 3.

Time zone and DST: dates are built with `DateTime(y, m, d, hour, minute)` in local time, so a DST change keeps the wall-clock time. The conversion to UTC for the RPC is done in S84, not here. Decided 2026-12-08: device local time. This is a deviation from Q-04, which used 18:00 UTC.

Owner examples (first match 18:00, Sat+Sun unless stated). Each row is the result of `validateScheduleWindow`:

| Case | slot 60 (capacity 6) | slot 75 or 90 (capacity 4) | slot 120 (capacity 3) |
|---|---|---|---|
| 870 matches, 2027-01-02 .. 2027-06-30 (52 playing days) | `tooManyMatches(17, 6, 145, 52)` | `tooManyMatches(17, 4, 218, 52)` | `tooManyMatches(17, 3, 290, 52)` |
| 870 matches, 2027-01-02 .. 2028-12-31 (210 playing days) | valid, peak 5 (210 days x 6 = 1260 >= 870) | `tooManyMatches(5, 4, 218, 210)` | `tooManyMatches(5, 3, 290, 210)` |
| 12 matches, Saturday only, 2027-01-02 .. 2027-01-23 (Jan 2, 9, 16, 23) | valid, 3 per day | valid, 3 per day (18:00, 19:30, 21:00) | valid, 3 per day |

The 2-year Sat+Sun case fits only at 60 minutes among the offered slots (5 per day needed; 75 and 90 give 4). Slots up to 72 minutes fit it.

## l10n keys

None. This spec has no user-facing strings. The validation errors are mapped to l10n keys in S84.

## Acceptance criteria

- [x] `ScheduleWindow` asserts `firstMatchHour` is `0..23`, `firstMatchMinute` is `0..59` and `slotMinutes >= 1` (no assert on `weekdays`: a `const` constructor cannot check set contents). `validateScheduleWindow` checks the weekday contents: values outside `1..7` count as missing, and when no valid weekday remains the result is `ScheduleWindowNoWeekdays`. The time part of `startDay` and `endDay` is ignored. The default `slotMinutes` is 90.
- [x] `validateScheduleWindow` returns the errors in the order given in Design notes and returns `null` for a valid window. For `tooManyMatches` the four fields are `requiredPerDay = ceil(M/D)`, `maxPerDay = capacity`, `minimumDaysNeeded = ceil(M/capacity)`, `candidateDays = D`.
- [x] `capacity = (1440 - firstMatchMinutes) ~/ slotMinutes`; with first match 18:00 this is 6, 4, 4, 3 for slots 60, 75, 90, 120.
- [x] `matchCount < 1` throws `ArgumentError` (not a result).
- [x] Closed window: candidate days are all days in `[startDay, endDay]` whose weekday is selected. Match `i` goes to candidate `(i*D) ~/ M`; the k-th match of a day starts at first match + `k*slotMinutes`.
- [x] Open window: match `i` goes to the i-th candidate day from `startDay` (one match per day), with no limit on the count.
- [x] `assignMatchDates` returns local `DateTime` values in match order. They are strictly increasing, the first is on or after `startDay`, and for a closed window the last is on or before `endDay`.
- [x] Every returned date has local `hour` and `minute` equal to the first match time plus `k*slotMinutes` for its k-th match of the day (checked across the 2027-03-28 and 2027-10-31 DST changes, see Tests).
- [x] 30 teams (870 matches), Sat+Sun, 2027-01-02 .. 2027-06-30, slot 90: `tooManyMatches(17, 4, 218, 52)`. At slot 120: `tooManyMatches(17, 3, 290, 52)`.
- [x] 870 matches, Sat+Sun, 2027-01-02 .. 2028-12-31, slot 60: valid; `planScheduleWindow` gives `dayCount: 210`, `maxPerDay: 5`. At slot 90: `tooManyMatches(5, 4, 218, 210)`.
- [x] 12 matches, Saturday only, 2027-01-02 .. 2027-01-23, slot 90: valid; 3 matches on each of Jan 2, 9, 16, 23 at 18:00, 19:30 and 21:00.
- [x] Fewer matches than days: 6 matches, Sat+Sun, 6-month window: each match on a different day; the gaps between used candidate days differ by at most one candidate day.
- [x] Open end: 12 matches, Saturday only, from 2027-01-02: last match on 2027-03-20 (12th Saturday), `planScheduleWindow.lastDate` on that day.
- [x] Open end with `{Monday, Wednesday}` from a Tuesday: first match on the next Wednesday; days alternate Wed/Mon.
- [x] Errors: `noWeekdays` (empty set); `endBeforeStart`; `noCandidateDays` (start and end on a Monday, weekdays `{Saturday}`); `slotDoesNotFit` (first match 23:30, `slotMinutes: 60`); `tooManyMatches(7, 6, 2, 1)` for 7 matches on one Saturday at slot 60.
- [x] `planScheduleWindow` throws `StateError` for an invalid window.
- [x] `assignScheduledDates` (S30) and its tests are unchanged.

## Tests to write

- `test/domain/schedule/schedule_window_test.dart`: the owner cases at slots 60 and 90 (6-month error with exact numbers, 2-year fit at 60 and error at 90, Saturday-only 12 matches at 90), fewer matches than days, open end, weekday alternation, all four errors plus `tooManyMatches(7, 6, 2, 1)`, capacity boundary (at slot 90: 4 matches on one day fit, 5 rejected; at slot 60: 6 fit, 7 rejected), DST days (Sat+Sun window 2027-03-27 .. 2027-04-04 with 6 matches and 2027-10-30 .. 2027-11-07 with 4 matches; each date has the local hour and minute of its slot), strictly increasing dates for 870 matches at slot 60, first and last date inside the window, `ArgumentError` for `matchCount 0`, `StateError` from `planScheduleWindow` on an invalid window.

No test may depend on the machine time zone for the time-of-day assertions; use local getters only.

## Open questions

All resolved on 2026-12-08:

- **Default slot length: resolved.** Default 90 minutes; S84 offers 60, 75, 90, 120 (owner decision). The 2-year Sat+Sun case fits only at 60 among these (see the table in Design notes).
- **Deviation from Q-04: resolved.** Dates are device-local 18:00 (and later slot times), not UTC 18:00. Recorded in Backtrack.
- **Time zone: resolved.** Device local time. A league is not tied to a time zone; the dates use the device's local civil time.
- **Playing days vs calendar days: resolved.** `minimumDaysNeeded` and `candidateDays` count playing days (days whose weekday is selected). The S84 messages say so.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] No strings added (no l10n change in this spec)
- [x] `lib/domain/CLAUDE.md` updated for the new file
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

None at approval (2026-12-08). Planned deviations, recorded here when implemented:

- **Dates are local, not UTC.** The legacy S30 rule builds 18:00 UTC. This spec builds the first match at 18:00 local civil time (owner decision 2026-12-08, device time zone). Q-04 is the reference for the change.
- **Default slot 90 minutes.** The legacy rule has no slot concept; the default is an owner decision.
- **Extra error variants and fields.** `ScheduleWindowSlotDoesNotFit`, `candidateDays` and `minimumDaysNeeded` were added to the owner's sketch (see Design notes).
- **No weekday assert in the constructor.** The owner sketch asserts `weekdays` is non-empty and within 1..7. The constructor is `const`, and a const constructor cannot check set contents, so only the hour, minute and slot asserts remain. `validateScheduleWindow` instead counts only the values in 1..7 as playing weekdays and returns `ScheduleWindowNoWeekdays` when none is left (empty set, 0, 8, -1). The same filter is used by the day generator, so an open window with no valid weekday cannot loop forever.
