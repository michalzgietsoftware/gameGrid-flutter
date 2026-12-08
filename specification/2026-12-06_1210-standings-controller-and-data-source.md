# S39 Standings controller and data source

**Status:** Done | **Release:** v0.5.0 Results & Standings | **ID:** S39

**Depends on:** `2026-12-06_1205-standings-domain-calc-and-sort.md`, `2026-12-06_1140-match-model-and-schedule-list.md`, `2026-12-06_1100-team-model-and-service.md`

## TLDR

`StandingsController` loads teams (`TeamService.list`) and FINISHED matches (`MatchService.listByLeague(status: finished)`), computes and sorts via S38, exposes rows with rank and loading/empty/error states. A separate `StandingsViewService` reads the SQL view only for parity verification in S49.

## Goal

Data and state for the Standings tab and the public league page (S45).

## Non-goals

- No UI (S40), no realtime (S41).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- API-STANDINGS, TAB-STANDINGS, `useLeagueStandings`, Q-06.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/controllers/standings_controller.dart` | create | controller |
| `lib/services/standings_view_service.dart` | create | interface reading `league_standings` (test/parity only) |
| `lib/services/supabase/supabase_standings_view_service.dart` | create | impl |

## Service API

None in this spec.

## Controller API

```dart
class StandingsController extends ChangeNotifier with LoadableController {
  StandingsController(this._teams, this._matches, this.leagueId);
  List<RankedStanding> get rows; bool get isEmpty;
  Future<void> load();
}
```

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] Rows are `rank` + `StandingRow`; empty league -> `isEmpty` true (old `StandingsEmptyState`).
- [x] Controller takes `TeamService` and `MatchService` by constructor; works with fakes.
- [x] Unknown team names do not occur (names come from `teams`); the old 'Unknown Team' fallback is unnecessary.
- [x] `StandingsViewService` is not used by production screens.

## Tests to write

- `test/controllers/standings_controller_test.dart`: load, empty, error, rank assignment
- `test/services/standings_view_service_test.dart`: mapping of view rows (nulls to 0)

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Recorded during implementation (S39, round 1):

- `RankedStanding` (`rank` 1-based, `row` a `StandingRow`) is defined in `lib/controllers/standings_controller.dart`, next to the controller that builds it. The spec only named the type.
- `StandingsViewRow` (the view row fields, numbers as `int`) is defined in `lib/services/standings_view_service.dart` next to its interface, not under `lib/models/`. The view is used only for parity tests (S49).
- `StandingsController` also exposes `refresh()` (silent reload, S41 needs it) and `skippedMatches` (FINISHED matches with an illegal final score, from the S38 `onInvalid` callback, so S40 can show a notice). Neither is in the spec's controller API.
- `refresh()` is a no-op while a load is in flight. Overlapping refreshes use their own sequence number: only the newest refresh commits, and a refresh is discarded when a load started after it. A successful refresh moves the state to ready (so a screen leaves the error state). The spec wording differs from `ScheduleListController.refresh`, which moves its token on success.
- A failed `load()` keeps the rows of the last successful fetch; the state is `error` with the AppError. When both fetches fail, the teams error is reported.
- "Service API: None in this spec" in the spec conflicts with the file table, which lists the `StandingsViewService` interface. The interface was created as the table says.
- `StandingsViewService` is NOT registered in `AppDependencies` (the spec allows this only when tests need it). The parity test builds `SupabaseStandingsViewService` directly on a `SupabaseClient` pointed at the stub server, the same way the other service tests do, so no registration is needed. Production screens do not use it.
- The view has no team name; the controller takes names from `teams` only, so the 'Unknown Team' fallback is not present.
- Tests: `test/controllers/standings_controller_test.dart` and `test/services/standings_view_service_test.dart` cover the list in the spec and a few more cases (retry after error, a FINISHED match with a missing score is not counted as skipped, a refresh after a successful fetch updates the rows).
