# S21 League detail shell and tabs

**Status:** Draft | **Release:** v0.3.0 Leagues | **ID:** S21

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

- [ ] Not-owner or unknown id -> `ErrorView` with 'League not found' (never reveals existence).
- [ ] Header shows 'Created', and 'Start Date' / 'Finished' only when `flags.lifecycle`.
- [ ] Tab index persists in the URL query (`?tab=schedule`) and survives reload.
- [ ] `LeagueDetailController` is created by the page `State` and handed to tab widgets by constructor (no GlobalKey).

## Tests to write

- `test/controllers/league_detail_controller_test.dart`: load ok, not found, reload
- `test/pages/league/league_detail_page_test.dart`: tabs switch and update URL

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
