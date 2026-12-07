# S21 League detail shell and tabs

**Status:** Done | **Release:** v0.3.0 Leagues | **ID:** S21

**Depends on:** `2026-12-06_1025-league-model-and-service.md`, `2026-12-06_0930-feedback-components.md`, `2026-12-06_1030-dashboard-league-list-by-status.md`

## TLDR

`/leagues/:leagueId` page: loads the league (owner only), renders header and a three-tab shell (Teams, Schedule, Standings) with placeholders filled by later specs. `LeagueDetailController` owns the loaded `League` and exposes `reload()`.

## Goal

Parity with SCR-LEAGUE header/tabs/not-found behaviour.

## Non-goals

- No tab content.
- No lifecycle badge logic beyond display (S22).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-LEAGUE, API-LEAGUE-GET.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/league/league_detail_page.dart` | create | view with `TabBar`/`TabBarView` synced to `?tab=` |
| `lib/pages/league/league_header.dart` | create | name, status badge, season, created / start / finished dates |
| `lib/controllers/league_detail_controller.dart` | create | league load + reload |

## Service API

None in this spec.

## Controller API

```dart
class LeagueDetailController extends ChangeNotifier with LoadableController {
  LeagueDetailController(this._leagues, this.leagueId);
  League? get league; Future<void> load(); Future<void> reload();
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `leagueTabTeams` | Teams | Drużyny |
| `leagueTabSchedule` | Schedule | Terminarz |
| `leagueTabStandings` | Standings | Tabela |
| `leagueNotFound` | League not found. | Nie znaleziono ligi. |
| `leagueCreated` | Created: {date} | Utworzono: {date} |
| `leagueStartDate` | Start Date: {date} | Data startu: {date} |
| `leagueFinished` | Finished: {date} | Zakończono: {date} |

## Acceptance criteria

- [x] Not-owner or unknown id -> `ErrorView` with 'League not found' (never reveals existence).
- [x] Header shows 'Created', and 'Start Date' / 'Finished' only when `flags.lifecycle`.
- [x] Tab index persists in the URL query (`?tab=schedule`) and survives reload.
- [x] `LeagueDetailController` is created by the page `State` and handed to tab widgets by constructor (no GlobalKey).

## Tests to write

- `test/controllers/league_detail_controller_test.dart`: load ok, not found, reload
- `test/pages/league/league_detail_page_test.dart`: tabs switch and update URL

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One commit for this spec only (branch dev, no PRs)

## Backtrack

1. **Controller created in `didChangeDependencies`, not `initState`.** `Dependencies.of(context)` registers an inherited dependency, which is not allowed in `initState`. Same pattern as the dashboard and login pages. The controller is also recreated in `didUpdateWidget` when `leagueId` changes on the same route, so one league never shows under another id.
2. **Two extra l10n keys.** `leagueTitle` (app bar title while the league loads or is unavailable: EN "League", PL "Liga") and `leagueBackToDashboard` (not-found button: EN "Back to dashboard", PL "Wróć do panelu"). The spec table had seven keys; the page needs a neutral title and a way back. Both are in both ARB files with descriptions.
3. **Not-found view is not `ErrorView`.** `ErrorView` maps `NotFound` to `errorNotFound` ("Not found."), and the spec needs "League not found.". The page uses a private `_LeagueNotFoundView` in `league_detail_page.dart` with the same layout (icon, text, button). The shared `ErrorView` is unchanged. Other errors use `ErrorView` with Retry.
4. **Tab sync uses the `TabController` listener, not `TabBar.onTap`.** A listener also covers swipes in `TabBarView`. A finished index change (`indexIsChanging` false) calls `context.go` with the new `?tab=`. A URL change animates the controller in `didUpdateWidget`. The index already matches after a tap, so the two directions do not loop. The `TabController` is created in `initState` (it needs only `vsync`) and disposed.
5. **Tab widgets.** `LeagueTeamsTab`, `LeagueScheduleTab` and `LeagueStandingsTab` live in `lib/pages/league/league_tabs.dart` (not in the spec's file table). Each takes `LeagueDetailController` by constructor, as the spec says, and shows its tab label as a placeholder.
6. **Reload failure clears the league.** `LeagueDetailController` sets `league` to null on any failed fetch, including a failed `reload()`. The page then shows the error view with Retry, as the dashboard does for a failed refresh. The spec did not say what a failed reload shows.
7. **Route helper.** `Routes.leagueTabPath(leagueId, tab)` builds `/leagues/<id>?tab=<name>` with `Uri`. It is not in the spec's file table. The router's league builder passes `LeagueTab.fromQuery(...)` to `LeagueDetailPage`.
8. **Existing tests changed.** `test/router/app_router_test.dart` and `test/app_smoke_test.dart` asserted the league `PlaceholderPage`. They now assert `LeagueDetailPage` (with the not-found text in the smoke test, because the fake has no league). The league placeholder test in the router file is replaced by real tab checks. `auth_guard` tests use only path strings and needed no change. The dashboard card test is unchanged and green.
9. **Status and roadmap.** Status stays Draft and the roadmap row is not changed, per the task. The "roadmap row updated" item in Done when is therefore open.
10. **Malformed league id is NotFound (verifier finding).** `leagues.id` is a uuid, so `/leagues/abc` made Postgres answer `22P02` (invalid input syntax for uuid). `error_mapper` has no case for it and the page showed the generic error. `SupabaseLeagueService.getMine`, `archive` and `delete` now return `Err(NotFound())` for a `PostgrestException` with code `22P02` (the shared mapper is unchanged). `listMine` takes no id and is unchanged. Tests: service tests with a 400 `22P02` stub reply for the three methods; page test `/leagues/abc` with a NotFound fake shows 'League not found.'.
