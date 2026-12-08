# S41 Standings refresh after results (revision-based)

**Status:** Done | **Release:** v0.5.0 Results & Standings | **ID:** S41

**Depends on:** `2026-12-06_1215-standings-table-ui.md`, `2026-12-06_1155-set-by-set-result-dialog.md`

## TLDR

Make standings and the schedule update right after a result is saved (shared `LeagueRevision` notifier) and add pull-to-refresh. Realtime subscription is NOT part of this spec (decided 2026-12-06: Backlog item "Realtime standings").

## Goal

Match the old invalidate-on-save behaviour.

## Non-goals

- No push notifications.
- No Supabase Realtime and no `supabase_realtime` publication change (Backlog).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- TAB-STANDINGS ('no live updates; invalidation after save'), README 'Supabase Realtime post-MVP', `useScheduleTab` (invalidates standings and league detail on save).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/controllers/league_revision.dart` | create | `ValueNotifier<int>` bumped by result submission, schedule generation, team changes; tabs listen |
| `lib/pages/league/league_detail_page.dart` | change | provide revision; reload league header on bump (status may flip PLANNED -> STARTED) |
| `lib/pages/league/schedule_tab.dart` | change | pull to refresh; the saved result calls `onResultSaved` (the owner refreshes) |
| `lib/pages/league/standings_tab.dart` | change | pull to refresh (`RefreshIndicator` around the table) |
| `lib/components/standings_table.dart` | change | vertical scroll always scrollable (`AlwaysScrollableScrollPhysics`) |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Design notes

**Decision (2026-12-06, owner):** only the revision-based refresh ships (parity with the old invalidate-on-save). Realtime needs the `matches` table in the `supabase_realtime` publication and RLS-aware filters: Backlog. Record: `docs/decisions/0006-optional-extras-scope.md`.

## Acceptance criteria

- [x] Saving a result refreshes standings, schedule and league header without manual action.
- [x] Pull-to-refresh on schedule and standings.

## Tests to write

- `test/controllers/league_revision_test.dart`: bump notifies listeners, removed listener, bump after dispose
- `test/pages/league/league_revision_refresh_test.dart`: saved result, generation, team add and delete each fetch the schedule, standings and header once; pull to refresh on schedule and standings makes one fetch
- `test/pages/league/schedule_tab_test.dart`: hook mode (no own fetch) and no-hook mode, pull to refresh

## Open questions

None. Resolved 2026-12-06: realtime is out of this spec and listed in the roadmap Backlog ("Realtime standings").

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings (none new)
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Recorded during implementation (S41, round 1):

- Files beyond the table: `lib/components/standings_table.dart` (the vertical scroll gets `AlwaysScrollableScrollPhysics`, so a parent `RefreshIndicator` can pull even when the table is short) and `lib/pages/league/standings_tab.dart` (the `RefreshIndicator`). Both schedule-tab and standings pull to refresh reuse the controllers' silent `refresh()`, which returns a `Future` the indicator awaits.
- `ScheduleTab` does not refresh itself when `onResultSaved` is set. The page's `LeagueRevision` listener refreshes the schedule list once, so one saved result makes one schedule fetch. Without the hook (the tab used on its own) the tab keeps its own silent refresh. The existing tab test that counted two fetches is split into both cases.
- No origin argument on `LeagueRevision.bump()`: the origin is skipped by the hook above, not by the notifier. `LeagueRevision` is a plain `ValueNotifier<int>` with `bump()`; the value only grows.
- Generation no longer calls `ScheduleListController.load()` and `LeagueDetailController.reload()` directly. It calls the new `ScheduleListController.clearFilter()` (the old date range may not fit the new matches, so the list falls back to the full range), then bumps the revision, and the listeners refresh. A saved result keeps the chosen range (tested).
- A silent schedule refresh keeps the error state. When the schedule is in error, the league-change listener calls `load()` instead, so a failed first load is retried in full.
- Team add, edit and delete: the page bumps after the team dialog or the delete dialog completes with true. The `TeamsController` still refreshes its own list after the mutation, as before.
- Existing test `teams_tab_schedule_flow_test.dart` expected one `listByLeague` call after generation. It now expects two (schedule and standings). The page-level tests are in `test/pages/league/league_revision_refresh_test.dart`.
- No new l10n keys, no service or controller API change.
- Review round 2: `LeagueDetailController.reload()` is non-destructive while a league is loaded. A failed background reload keeps the league and the ready state and sets `refreshError` (not shown in the UI; no l10n key was added). NotFound still clears the league and shows the error. `load()` is unchanged. Without a loaded league a reload behaves as a load. The existing "failed reload clears it" test now asserts the new behaviour.
- Review round 2: the S40 standings fetch tests moved from `league_detail_page_test.dart` to `test/pages/league/league_detail_standings_refresh_test.dart` (the page test was 581 lines). New page-level tests are in `league_revision_refresh_test.dart`.
- Review round 2: `StandingsTable` and `StandingsTab` doc comments rewrapped to 100 columns.
