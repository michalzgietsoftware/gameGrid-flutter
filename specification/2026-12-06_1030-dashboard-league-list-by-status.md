# S19 Dashboard: league list grouped by status

**Status:** Done | **Release:** v0.3.0 Leagues | **ID:** S19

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

- [x] Sections titled 'Planned Leagues (n)', 'Active Leagues (n)', 'Finished Leagues (n)' appear only when non-empty and only when `flags.lifecycle`; otherwise one flat list (planned + started + finished, in that order).
- [x] Card shows name, season, status badge (lifecycle flag), 'Starts: <date>' (lifecycle flag and start date), whole card tappable and keyboard-activatable -> `/leagues/:id`.
- [x] Empty state with 'Create Your First League' button (opens S20 form).
- [x] Error state with Retry; pull-to-refresh on mobile; data is reloaded when returning to the page.

## Tests to write

- `test/controllers/dashboard_controller_test.dart`: grouping, empty, error, refresh
- `test/pages/dashboard/dashboard_page_test.dart`: sections vs flat, card tap navigates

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

1. **`LoadableController.run` gained `showLoading` (default true).** Not in the file table. The refresh must not flash the loading state, and the mixin's `run` always entered `loading`. `run(action, showLoading: false)` keeps the state until the result arrives. Covered in `test/controllers/base_controller_test.dart`. Existing callers are unchanged.
2. **Refresh semantics.** `DashboardController.refresh()` uses `showLoading: false`: the groups on screen stay, and a failed refresh keeps them too (`state` becomes `error` and the page shows the error view with Retry = refresh). `load()` (first load and retry after a failed first load) shows loading. Extra API beyond the spec: `total`, `hasLoaded`.
3. **Reload on return.** The card uses `context.go` (as the spec says), not an awaited push. `go` replaces the dashboard route, so the page is disposed; visiting `/dashboard` again builds a new page and loads again. No `refresh()` on route re-entry was needed.
4. **EmptyView action.** `EmptyView` now shows the action whenever `actionLabel` is non-null; a null `onAction` shows it disabled. The old rule hid it, but the spec wants the CTA visible and disabled until S20. Test updated in `test/components/feedback_views_test.dart`.
5. **Grid columns.** The spec said "2-3 columns on wide". Implemented 1 column below 600 dp of content width, 2 from 600 dp, 3 from 900 dp (content width, not window width). Rows are plain `Row`s, not a nested `GridView`, so the page keeps one scroll view for pull-to-refresh.
6. **Error after a failed refresh.** The error replaces the list (ErrorView with Retry) instead of an inline banner above the list. Simpler; revisit if S20/S23 need the list visible during errors.
7. **Start date format.** `intl` `DateFormat.yMMMd(<locale tag>)` instead of the legacy `PPP`. Localized by the current locale; the Polish symbols come from the Flutter global delegates.
8. **Status badge.** Uses the existing theme-independent `AppColors.planned/started/finished` as a dot, with the label in `textPrimary` (contrast of the status colours on white is only 3:1 for the text itself). No palette tokens added.
9. **Routes helper.** `Routes.leaguePath(id)` added (URI-encodes the id). Route table: `/dashboard` builder is `DashboardPage`.
10. **Wiring.** `bootstrapApp` builds one `provider` (`supabase ?? SupabaseProvider()`) shared by `SupabaseAuthService` and `SupabaseLeagueService`; the league service gets `currentUserId: () => auth.currentUser?.id`. `AppDependencies.leagues` is required; test constructions were updated (`fakeDependencies`, `testAppDependencies`, user menu, top bar, profile, login, update password tests).
11. **Header button and empty CTA.** Both are rendered with `onPressed: null`. S20 enables them.
12. **Status line and roadmap.** The spec's Status and the roadmap row were left unchanged, as the task asked. The Done-when item "roadmap row status updated" is therefore not ticked here.
