# S33 Match model, MatchService (read) and Schedule tab list

**Status:** Done | **Release:** v0.4.0 Teams & Schedule | **ID:** S33

**Depends on:** `2026-12-06_1100-team-model-and-service.md`, `2026-12-06_1040-league-detail-shell-and-tabs.md`, `2026-12-06_0930-feedback-components.md`

## TLDR

`Match`, `MatchTeam`, `SetScores` models, `MatchService.listByLeague`, and the Schedule tab: date-range filters, match rows with logos, score or 'vs', set chips, status pill, legend, empty states. Row tap is wired by S36.

## Goal

Parity with TAB-SCHEDULE (read-only part).

## Non-goals

- No result entry (S36), no match detail navigation (S43, link added there).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- TAB-SCHEDULE, API-MATCH-LIST, `ScheduleMatchList.tsx`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/match.dart` | create | `Match {id, scheduledAt, status, homeScore?, awayScore?, setScores?, homeTeam, awayTeam}`, `MatchStatus {scheduled, finished}` |
| `lib/models/set_scores.dart` | create | `SetScores {List<SetScore> sets}`, `SetScore {home, away}` |
| `lib/services/match_service.dart` | create | interface |
| `lib/services/supabase/supabase_match_service.dart` | create | impl (select with embedded `home_team:home_team_id(id,name,logo_url)`) |
| `lib/pages/league/schedule_tab.dart` | create | view |
| `lib/pages/league/match_row.dart` | create | row |
| `lib/controllers/schedule_list_controller.dart` | create | matches + filter state |

## Service API

```dart
abstract class MatchService {
  Future<Result<List<Match>>> listByLeague(String leagueId, {MatchStatus? status});
  // result submission: S35, detail for public pages: S42
}
```

## Controller API

```dart
class ScheduleListController extends ChangeNotifier with LoadableController {
  List<Match> get all; List<Match> get visible; DateTimeRange get fullRange; DateTimeRange get filter;
  Future<void> load(); void setFilter(DateTimeRange r);
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `scheduleEmpty` | Schedule will be available after generating the match calendar. | Terminarz będzie dostępny po wygenerowaniu kalendarza meczów. |
| `scheduleDateFrom` | Date from | Data od |
| `scheduleDateTo` | Date to | Data do |
| `scheduleNoMatchesInRange` | No matches in the selected date range. Change the filters to display the schedule. | Brak meczów w wybranym zakresie dat. Zmień filtry. |
| `matchPlanned` | Planned | Zaplanowany |
| `matchFinished` | Finished | Zakończony |
| `matchVs` | vs | vs |

## Acceptance criteria

- [x] Ordered by `scheduled_at asc`; optional `status` filter parameter exists on the service.
- [x] Date filters default to first match date and last match date + 1 day; filtering is by local calendar day, inclusive.
- [x] Date and time use `intl` with the active locale (no hardcoded `pl-PL`).
- [x] FINISHED row shows `H:A` and `25:20, 25:18, ...`; SCHEDULED shows 'vs'. Status pill Planned/Finished with legend.
- [x] Empty states for no matches and for empty filter range.

## Tests to write

- `test/models/match_test.dart`: json with and without set_scores
- `test/controllers/schedule_list_controller_test.dart`: default range, filtering, boundaries
- `test/pages/league/schedule_tab_test.dart`: row rendering

## Open questions

None.

## Backtrack

Deviations from this spec made during implementation (date 2026-12-07):

- `ScheduleListController.fullRange` and `filter` return `DateTimeRange?`, null when there are no matches (the spec's non-null signature has no range to return then). `visible` is empty in that case. The controller takes the league id in its constructor, like `TeamsController`, and `load()` resets a chosen filter to `fullRange`.
- The date fields are read-only `InputDecorator`s in an `InkWell` that open `showDatePicker`, not text fields. Both pickers are bounded so that Date from never passes Date to.
- The Schedule tab reload after generation is a direct call: `LeagueDetailPage._onScheduleCreated` calls `ScheduleListController.load()`. No `lastCreated` listener.
- `LeagueScheduleTab` is replaced by `ScheduleTab` in `schedule_tab.dart` and removed from `league_tabs.dart` (only Standings stays a placeholder). `league_detail_page_test.dart`, `app_router_test.dart` and `teams_tab_schedule_flow_test.dart` now reference `ScheduleTab`.
- `MatchStatusPill` is a public widget in `match_row.dart`, shared by the row and the legend, so no extra file is needed.
- `Match.toJson`, `MatchTeam.toJson`, `SetScores.toJson` and `SetScore.toJson` were added (the models rule in `CLAUDE.md` asks for `fromJson` and `toJson`).
- `SupabaseMatchService` maps a malformed league id (22P02) to `NotFound`, as the team and league services do. The spec did not say so.
- Overlapping `load()` calls (the initial load still in flight when the page reloads after generation): each call takes a token and only the newest one commits `_matches` and resets the filter. An older answer that arrives last is ignored. Covered by two tests in `test/controllers/schedule_list_controller_test.dart`.
- Files beyond the spec table: `test/fakes/fake_match_service.dart`, the test files named in the tests section plus `test/services/supabase_match_service_test.dart` and `test/pages/league/match_row_test.dart`; `lib/app_dependencies.dart` and `lib/app_bootstrap.dart` (`matches` wiring); `test/helpers/test_dependencies.dart` and five test files that build `AppDependencies` directly (`matches: FakeMatchService()`); the ARB files and the regenerated `lib/l10n/generated/`.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
