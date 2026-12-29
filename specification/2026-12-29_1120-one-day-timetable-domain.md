# S149 One-day tournament timetable (pure Dart)

**Status:** Approved | **Release:** v0.10.0 Teams & managers | **ID:** S149

**Depends on:** `2026-12-06_1125-schedule-generator-domain.md`, `2026-12-29_1100-tournaments-design-record.md`, `2026-12-29_1115-knockout-bracket-domain.md`

## TLDR

Pure Dart planner that gives every group match a time and a court on one day, and every knockout node a planned time and court, from the number of courts, the first match time, the slot length and the break between stages. A team never plays twice in a slot and avoids two slots in a row when another match can fill the place. It returns the estimated end time so the form can warn before anything is saved.

## Goal

1. `planGroupStage(groups, courts, firstMatchAt, slotMinutes)`: round robin per group from S30 (`round_robin.dart`), then greedy slot filling (S145 section 7).
2. `planKnockout(bracket, courts, startAt, slotMinutes)`: planned time and court per node; final and third place in one slot when `courts >= 2`.
3. `estimateDay(...)` returns slots used and the end time for the form, for both formats, without team ids (only counts).

## Non-goals

- No multi-day plans (the S83 window stays for leagues and playoffs).
- No referee availability (Backlog).
- No re-planning after a delay; times are planned once (owner edits a match time by the existing means, if any).

## Legacy behaviour reference

NEW. S30 round robin is reused for pairs.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/domain/tournament/timetable.dart` | create | `PlannedMatch`, `PlannedNode`, `planGroupStage`, `planKnockout`, `estimateDay` |
| `test/domain/tournament/timetable_test.dart` | create | slot rules, examples |

## Service API

None.

## Controller API

None. Domain API:

```dart
class PlannedMatch { final String groupName; final String homeTeamId; final String awayTeamId; final DateTime scheduledAt; final int court; }
class PlannedNode { final int round; final int position; final DateTime plannedAt; final int court; }
List<PlannedMatch> planGroupStage(Map<String, List<String>> groups, {required int courts, required DateTime firstMatchAt, required int slotMinutes});
List<PlannedNode> planKnockout(Bracket bracket, {required int courts, required DateTime startAt, required int slotMinutes});
class DayEstimate { final int groupSlots; final int knockoutSlots; final DateTime endsAt; }
DayEstimate estimateDay({required List<int> groupSizes, required int bracketSize, required bool thirdPlace, required int courts, required DateTime firstMatchAt, required int slotMinutes, required int stageBreakMinutes});
```

## l10n keys

None.

## Acceptance criteria

- [ ] No slot has more matches than courts; no team appears twice in a slot; courts are numbered from 1.
- [ ] For groups 4, 4, 4, 3 on 3 courts: 21 matches; no team plays two consecutive slots when a free match exists that could take its place (checked by a brute-force test oracle on small cases).
- [ ] The S145 example (15 teams, 4 groups, q = 2, 3 courts, 75 minutes, 09:00, break 15) estimates an end at or after 23:00, matching section 7.
- [ ] Knockout rounds start after the previous round's last slot; bye nodes get no slot; final and third place share a slot on 2 or more courts, follow each other on 1 court.
- [ ] Times are built in the local time zone of the given `DateTime` and are returned as UTC-safe values (`toUtc()` round-trip test).

## Tests to write

- `test/domain/tournament/timetable_test.dart`

## Open questions

- Minimum rest between two matches of a team (a hard rule instead of "avoid when possible"). Default: soft rule only.

## Done when

- [ ] `flutter analyze` clean, `flutter test` green with the tests above
- [ ] Acceptance criteria checked; roadmap row and header status updated
- [ ] One PR
