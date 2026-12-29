# S162 UI polish after the v0.9.2 review: gold primary actions, section headings, admin panel, fresh assets

**Status:** Done | **Release:** v0.9.2 Admin panel | **ID:** S162

**Depends on:** `2026-12-29_1000-admin-role-panel-and-user-roles.md`, `2026-12-29_1010-admin-account-actions.md`

## TLDR

Owner review of v0.9.2 on the test site (2026-12-29). Primary actions get a gold fill that matches the brand (the amber of the selected navigation item) instead of the blue fill or a plain blue link. Dashboard section actions sit in the heading row, at its right edge. The admin panel gets surfaces and visibly tappable rows. A few header and toolbar alignments are fixed. The web host revalidates the Flutter assets on every load, so a deploy never shows a stale icon font, and the footer shows the right version on the test site.

## Goal

The owner sees at a glance where the actions are and which build is deployed.

## Non-goals

- The rest of the review (narrow layout, empty-state placement, standings contrast): a later spec after the next round of testing.
- New screens, new l10n keys, backend changes.
- Changing text, outlined or tonal buttons (they stay blue or neutral); only `FilledButton` turns gold.

## Legacy behaviour reference

NEW (owner review 2026-12-29). Builds on the S139 dashboard sections, the S143/S144 admin panel, the S80 palette and the S53 caching headers.

## Findings this spec fixes

1. Dashboard section actions (`Create New League`, `Create team`) sit right after the heading text, or under the list (`Create team`, `All my teams`), as blue text links that are hard to see.
2. Primary actions are blue (`accentFill`) while the brand accent is amber.
3. Admin panel: two icons are missing (`Send password reset link`, the `Administrator` line). Cause: `/assets/*` is cached for a week without revalidation (`netlify.toml`), and Flutter web emits the tree-shaken `assets/fonts/MaterialIcons-Regular.otf` under a fixed name. A browser keeps the icon font of an older deploy, which lacks the glyphs added since. The deployed font has both glyphs (checked 2026-12-29).
4. Admin panel: the users list and the account details sit directly on the painted backdrop; the user rows do not look tappable.
5. Back button sits at the left edge of the window, far from the content column.
6. League header: the start date edit icon sits at the right edge, far from the `Start Date` text.
7. League Teams tab: `Add team` and `Generate schedule` take two right-aligned rows.
8. The footer on the test site shows `v0.9.0-dev.1-29-g<sha>` during the v0.9.2 tests: only `v0.9.0-dev.1` is on `origin`, so `git describe` in CI falls back to it.

## Design notes

- **Gold token.** `AppPaletteFixed.gold = #FFB300` (the dark `navSelected` value) and `AppPaletteFixed.onGold` (a near-black, at least 4.5:1 on gold); accessors `AppColors.gold` / `AppColors.onGold` in `tokens.dart`; a row in `test/design/palette_test.dart` (onGold on gold >= 4.5:1). One value for both themes: the dark text keeps the contrast on the light theme too.
- **Filled button.** `AppThemeComponents.filledButton` uses `gold` / `onGold` (disabled colours unchanged). Every `FilledButton` in the app becomes gold (Add team, Add member, dialog Save and so on); `FilledButton.tonal` keeps its own style.
- **Section heading.** `DashboardSectionFrame`: the heading row puts the action at the end (`Spacer` or `MainAxisAlignment.spaceBetween`), vertically centred with the title; the title still ellipsises before the action does. The action is a compact `FilledButton` (gold). `LeaguesSection`: `Create New League` (TestId `create-league-button` kept) is a `FilledButton` with an add icon. `TeamsSection`: `Create team` (team owner only) moves into the heading `action` as a `FilledButton`; `All my teams` stays under the list as a `TextButton`.
- **Admin panel.** `AdminUsersTab`: the result list and the details panel each sit on a card surface (`Card` or the theme surface with `AppRadius`), like the league cards. Each user row is an `InkWell`/`ListTile` with a hover and selected state and a trailing `chevron_right`. Role chips stay read-only.
- **Back button.** `AppScaffold`: when the side margin has room, the button sits just left of the content column (`bodyLeft - button width - AppSpacing.xs`) instead of at `backButtonInset` from the window edge; the narrow-viewport rule (top clearance) is unchanged.
- **Start date.** `LeagueHeader`: the edit `IconButton` follows the `Start Date` text in the same row (no `Expanded` pushing it to the edge); its 48 dp target stays.
- **Teams tab toolbar.** `TeamsTab`: `Add team`, the schedule info button and `Generate schedule` in one `Wrap` row aligned to the end; on a narrow width they wrap.
- **Fresh assets.** `netlify.toml`: `/assets/*` gets `Cache-Control = "public, max-age=0, must-revalidate"` (the ETag makes an unchanged file a cheap 304), and the comment block explains the icon font. `/canvaskit/*` keeps its week (it changes only with the Flutter pin).
- **Version on the test site.** No code change: `scripts/version.sh` is right; the tags must be on `origin` before the test deploy. The Finish of this spec pushes its own `v0.9.2-dev.2` tag after the owner approves; the missing older tags (`v0.9.1-dev.1..7`, `v0.9.2-dev.1`) go to `hitl-todo.md` for the owner.

## Files to create / change

- `lib/design/palette.dart`, `lib/design/tokens.dart`, `lib/design/theme_components.dart`
- `lib/pages/dashboard/dashboard_section_frame.dart`, `lib/pages/dashboard/leagues_section.dart`, `lib/pages/dashboard/teams_section.dart`
- `lib/pages/admin/admin_users_tab.dart` (and `admin_user_details.dart` only if the card needs it)
- `lib/components/app_scaffold.dart`
- `lib/pages/league/league_header.dart`, `lib/pages/league/teams_tab.dart`
- `netlify.toml`
- Tests: `test/design/palette_test.dart`, the widget tests of the changed pages and components (section frame action at the end, Create team in the teams heading for a team owner and absent otherwise, user row chevron, back button position on a wide viewport, start date icon next to the text)
- Docs: `lib/pages/CLAUDE.md`, `lib/design/CLAUDE.md`, `lib/components/CLAUDE.md` where a described behaviour changes; `hitl-todo.md` (push the missing tags)

## Acceptance criteria

- [x] `FilledButton` is gold with dark text in both themes; the palette test checks the pair.
- [x] Dashboard: `Create New League` and `Create team` are gold buttons at the right end of their heading rows; `All my teams` stays under the team list; without the role the action is absent.
- [x] Admin panel: the list and the details sit on card surfaces; user rows show a chevron and a hover state.
- [x] Back button sits next to the content column on wide viewports; narrow behaviour unchanged.
- [x] Start date edit icon sits right after the date text.
- [x] Teams tab: Add team and Generate schedule share one row on a wide viewport.
- [x] `netlify.toml`: `/assets/*` revalidates on every load.
- [ ] After the tag push and the test deploy, the footer shows `v0.9.2-dev.2...`.
- [x] `dart format`, `flutter analyze`, `flutter test`, `scripts/audit_claude_md.sh`, `scripts/loc_check.sh`, `scripts/check_specs.sh` pass.
- [ ] One PR.

## Tests

Widget tests listed above; existing e2e identifiers unchanged (`create-league-button`).

## Open questions

None (owner request 2026-12-29: gold background for the section actions, in line with the heading, at its right edge).

## Backtrack

- `ScheduleGenerateSection` got an optional `leading` widget (extra constructor parameter, not in the Files list): the Teams tab passes Add team there, so Add team, the info button and Generate schedule are children of the one existing `Wrap`. The frozen-reason and refresh-error texts now sit below the whole schedule section (button row, min-teams info box and success banner); they were under Add team.
- Back button: `left = max(backButtonInset, bodyLeft - backButtonExtent - AppSpacing.xs)`; on narrow viewports it stays at the 8 dp inset.
- Admin users tab: the list is one `Card` around the `ListView` (rows keep `ListTile`, with `hoverColor` / `selectedTileColor` from `navSelectedTint`); `admin_user_details.dart` unchanged (the wide panel wraps it in a `Card`).
- Start date row: `Expanded` became `Flexible` so the icon follows the text.
- Iteration 2: `FilledButton.tonal` / `tonalIcon` read the same `FilledButtonThemeData`, so they turned gold too. New `lib/design/tonal_button_style.dart` (`tonalButtonStyle(context, {minimumSize})`: accentFill, white text) is applied at the 11 tonal call sites, so they stay blue (the spec says they keep their style). New file, not in the Files list.
- Iteration 2: `DashboardSectionFrame` row is now title `Expanded` plus the action in a `ConstrainedBox` (max 60 % of the row), so the action ends at the row end; new test `dashboard_section_frame_test.dart`.
- Tests: the existing theme and dashboard tests that expected the blue `FilledButton` or the `TextButton` Create New League were updated.
- Tests (s162-fix): the start date test measures the painted line with `RenderParagraph.getMaxIntrinsicWidth(double.infinity)` instead of `textSize`, because `textSize` is the layout box (752 dp under `Expanded`) and cannot kill the `Flexible` -> `Expanded` mutation. New test files `test/design/tonal_button_style_test.dart` (tonal style per brightness, disabled case) and `test/pages/dashboard/dashboard_section_frame_test.dart` (action at the heading row end, long title ellipsis) were not in the Files list.
