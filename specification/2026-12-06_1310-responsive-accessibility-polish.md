# S51 Responsive layout and accessibility polish

**Status:** Draft | **Release:** v0.7.0 Parity hardening (e2e, polish, cutover) | **ID:** S51

**Depends on:** `2026-12-06_1215-standings-table-ui.md`, `2026-12-06_1155-set-by-set-result-dialog.md`, `2026-12-06_1110-team-create-edit-dialogs.md`

## TLDR

Sweep all screens for phone/tablet/desktop layouts, keyboard navigation on web, focus order, semantics labels, contrast, text scaling and Polish text overflow.

## Goal

Reach at least the old app's a11y level (tab roles, labelled inputs, live regions) on every screen.

## Non-goals

- No redesign.
- No dark-mode toggle.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Section 3 accessibility bullet, `eslint-plugin-jsx-a11y` expectations in the old project.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `test/a11y/semantics_test.dart` | create | per-screen `meetsGuideline(...)` checks (tap target, labeled) |
| `lib/**` | change | fixes found by the sweep |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] All interactive widgets >= 48 dp tap target and have labels.
- [ ] Dialogs trap focus and close with Esc on web; Enter submits forms.
- [ ] No overflow at 320 dp width and 200 % text scale for the screens in the route table.
- [ ] Polish strings (longest 30 % more) do not clip in buttons and table headers.

## Tests to write

- `test/a11y/semantics_test.dart`: guideline checks on login, dashboard, league tabs, result dialog, match page

## Open questions

None.

## Backtrack

Iteration 1 (sweep and guideline checks):
- `lib/components/app_top_bar.dart` (not in the file table): the brand link gets a 48 dp minimum height (`kMinInteractiveDimension`).
- `test/a11y/dialog_keyboard_test.dart` (not in the file table): the dialog keyboard checks, next to the guideline file.
- `test/a11y/overflow_sweep_test.dart` (not in the file table): the route-table overflow sweep at 320 dp and text scale 2 (EN and PL).
- `test/pages/match/match_page_harness.dart` (not in the file table): `pumpMatchPage` takes a `locale` for the Polish sweep.

Iteration 2 (layout defects left open in iteration 1):
- `lib/components/app_top_bar.dart`: below 480 dp or at a text scale above 1.3, the signed-out Sign In / Sign Up buttons collapse into one 48 dp `PopupMenuButton` (`_AuthMenu`, tooltip `userMenuAccount`, items Sign In and Sign Up); the wide layout is unchanged. Each page action is capped at 40 % of the bar width. No new l10n keys.
- `lib/pages/dashboard/dashboard_page.dart`: the "Create New League" label is one line with an ellipsis, so it fits the capped action at 320 dp and text scale 2. This is a clip at that size (not checked in the Polish no-clip sense; see the open boxes).
- `lib/components/pinned_tab_bar_delegate.dart` (new, not in the file table): `PinnedTabBarDelegate`, the pinned tab bar for the NestedScrollView headers.
- `lib/pages/league/league_detail_page.dart` and `lib/pages/public/public_league_page.dart`: the header (and the read-only notice on the public page) scroll as slivers of a `NestedScrollView`, the tab bar is pinned, the tab views are the body. At the initial position this removes the bottom overflows that the iteration 1 layout reported at 320 dp and text scale 2 (444 dp league, 4 dp public PL). It did not fix the scrolled-away state: see iteration 3.

Iteration 3 (verifier findings: tab content under the pinned tab bar, Teams tab overflow once the header scrolled away):
- `lib/pages/league/league_detail_page.dart` and `lib/pages/public/public_league_page.dart`: the pinned tab bar is wrapped in `SliverOverlapAbsorber` (handle from `NestedScrollView.sliverOverlapAbsorberHandleFor`), so each tab's scroll view can take the overlap.
- `lib/pages/league/tab_scroll_view.dart` (new, not in the file table): `TabScrollView`, a `CustomScrollView` with `SliverOverlapInjector` first (left out when there is no `NestedScrollView` above, e.g. a tab pumped alone in a test), optional `RefreshIndicator`.
- `lib/pages/league/teams_tab.dart`: the add button, the schedule section and the team list are slivers of a `TabScrollView`; loading, error and empty states are `SliverFillRemaining`. The `Expanded` list is gone. Behaviour and texts are unchanged; no test assertion needed a change.
- `lib/pages/league/schedule_tab.dart`: the date fields and legend are the first sliver, the match rows a `SliverList` (no nested list), the empty range a `SliverFillRemaining`; pull to refresh wraps the `TabScrollView`.
- `lib/pages/league/standings_tab.dart`: the notice is the first sliver, then the table. The table was meant to keep its own vertical scroll inside a `SliverFillRemaining` with the `RefreshIndicator` around it. That was a defect, not a design: the inner scrollable took every drag, so rows below the viewport could not be reached (fixed in iteration 4).
- `test/a11y/overflow_sweep_test.dart`: new cases for the league page (all three tabs) and the public page (Standings and Schedule), EN and PL, 320 dp, text scale 2: the header is flung away, `TabBar` is found (precondition), the tab body is moved back to its top, then the first content is checked to be at or below the tab bar's bottom and no exception is thrown. The schedule case checks the date field's tap target (InkWell), not the floating label, which sits on the outline by design.
- Existing team, standings and schedule tab tests, the league page tests and the sweep cases pass unchanged.
- Existing top-bar, auth and profile tests pass unchanged; no test assertion was weakened.

Iteration 4 (verifier findings: standings rows below the viewport unreachable on a phone, header stuck while dragging the table; owner-approved extra repair):
- `lib/components/standings_table.dart`: new parameter `scrollVertically` (default true, so every other use is unchanged). False returns the pinned-plus-horizontal row without the table's own vertical `SingleChildScrollView`; horizontal scroll and the pinned columns are the same.
- `lib/pages/league/standings_tab.dart`: the table is a `SliverToBoxAdapter` with `scrollVertically: false` inside the tab's `TabScrollView`, and `TabScrollView(onRefresh: controller.refresh)` is the only scrollable and the `RefreshIndicator` (depth 0). Teams and schedule use the same shape.
- `lib/pages/public/public_league_page.dart`: no change; its Standings tab is the same `StandingsTab`, so it gets the same fix.
- `test/pages/league/standings_reach_test.dart` (new, not in the file table): league page, 14 teams, 360x640 dp, dp 1: the last row starts below the viewport, dragging the table brings it on screen (top < 640) and the TabBar moves up (the header scrolls away); pull to refresh on the table makes one standings fetch. Checked by a mutation: with `scrollVertically: true` the last row stays at 750 dp and the test fails.
- `test/pages/public/public_standings_reach_test.dart` (new, not in the file table): the same checks on the public page with 30 teams (with 14 the last row is already visible on that shorter header).

Acceptance status: all four acceptance boxes stay unticked (the evidence below is partial for each); the spec stays Draft.
- Focus trap (Tab cycling inside the dialog) is not tested: only that focus starts in the top route is. The box stays open.
- Tap targets and labels: proven for login, dashboard, the three league tabs, the result dialog and the match page (owner and public) only. Other screens are not in the guideline checks, so the box stays open.
- Standings reachability (iteration 4): the last row is reached by dragging on a phone (league page 14 teams, public page 30 teams) and pull to refresh works; this is not a box on its own, it only supports the overflow and tap-target boxes.
- Overflow at 320 dp and text scale 2: proven for the route screens in the sweep (login, register, forgot and update password, profile, 404, dashboard, league tabs, public, match, EN and PL), and the league and public tabs with the header scrolled away (iteration 3). Landing, auth callback and splash are not in the sweep (landing has a 320 dp test at text scale 1).
- Polish no clip: the sweep shows no layout exception in Polish, but the dashboard action label is ellipsized at 320 dp and text scale 2 in both locales, so the box stays open.
- Esc and Enter: Escape closes the team, create-league and result dialogs, and Enter submits the team dialog (name, then logo). Login, register, reset, update password, profile and create-league already had Enter tests. The box also names focus trap, so it stays open.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
