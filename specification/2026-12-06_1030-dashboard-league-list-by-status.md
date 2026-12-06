# S19 Dashboard: league list grouped by status

**Status:** Draft | **Release:** v0.3.0 Leagues | **ID:** S19

**Depends on:** `2026-12-06_1025-league-model-and-service.md`, `2026-12-06_0930-feedback-components.md`, `2026-12-06_0935-feature-flags-and-env-name.md`, `2026-12-06_0950-route-guard-and-redirects.md`

## TLDR

`/dashboard` screen: loads own leagues, groups them in Planned / Active / Finished sections (or a flat list when `lifecycle` is off), league cards with status badge and start date, loading skeleton, error with retry, empty state. Create / delete / archive buttons are wired by S20 / S23.

## Goal

Parity with SCR-DASHBOARD (list part).

## Non-goals

- No create form (S20), no delete/archive actions (S23).
- No archived-leagues view (not in old app).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-DASHBOARD, `LeagueCard`, `EmptyState`, `LoadingSkeleton`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/dashboard/dashboard_page.dart` | create | view |
| `lib/pages/dashboard/league_card.dart` | create | card with slots for action buttons |
| `lib/controllers/dashboard_controller.dart` | create | loads and exposes groups |
| `lib/components/status_badge.dart` | create | badge using S01 status colours |

## Service API

None in this spec.

## Controller API

```dart
class DashboardController extends ChangeNotifier with LoadableController {
  DashboardController(this._leagues);
  GroupedLeagues get groups; int get total;
  Future<void> load(); Future<void> refresh();
}
```

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `dashboardTitle` | Dashboard | Panel |
| `dashboardCreateLeague` | Create New League | Utwórz nową ligę |
| `dashboardPlanned` | Planned Leagues ({count}) | Planowane ligi ({count}) |
| `dashboardActive` | Active Leagues ({count}) | Trwające ligi ({count}) |
| `dashboardFinished` | Finished Leagues ({count}) | Zakończone ligi ({count}) |
| `dashboardStarts` | Starts: {date} | Start: {date} |
| `dashboardEmptyTitle` | No leagues yet | Brak lig |
| `dashboardEmptyBody` | Create your first volleyball league. You will be able to add teams, generate schedules and track standings. | Utwórz pierwszą ligę siatkówki. Dodasz drużyny, wygenerujesz terminarz i będziesz śledzić tabelę. |
| `dashboardEmptyCta` | Create Your First League | Utwórz pierwszą ligę |
| `statusPlanned` | PLANNED | PLANOWANA |
| `statusStarted` | STARTED | TRWA |
| `statusFinished` | FINISHED | ZAKOŃCZONA |

## Acceptance criteria

- [ ] Sections titled 'Planned Leagues (n)', 'Active Leagues (n)', 'Finished Leagues (n)' appear only when non-empty and only when `flags.lifecycle`; otherwise one flat list (planned + started + finished, in that order).
- [ ] Card shows name, season, status badge (lifecycle flag), 'Starts: <date>' (lifecycle flag and start date), whole card tappable and keyboard-activatable -> `/leagues/:id`.
- [ ] Empty state with 'Create Your First League' button (opens S20 form).
- [ ] Error state with Retry; pull-to-refresh on mobile; data is reloaded when returning to the page.

## Tests to write

- `test/controllers/dashboard_controller_test.dart`: grouping, empty, error, refresh
- `test/pages/dashboard/dashboard_page_test.dart`: sections vs flat, card tap navigates

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
