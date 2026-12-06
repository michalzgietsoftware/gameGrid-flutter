# S39 Standings controller and data source

**Status:** Draft | **Release:** v0.5.0 Results & Standings | **ID:** S39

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

- [ ] Rows are `rank` + `StandingRow`; empty league -> `isEmpty` true (old `StandingsEmptyState`).
- [ ] Controller takes `TeamService` and `MatchService` by constructor; works with fakes.
- [ ] Unknown team names do not occur (names come from `teams`); the old 'Unknown Team' fallback is unnecessary.
- [ ] `StandingsViewService` is not used by production screens.

## Tests to write

- `test/controllers/standings_controller_test.dart`: load, empty, error, rank assignment
- `test/services/standings_view_service_test.dart`: mapping of view rows (nulls to 0)

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
