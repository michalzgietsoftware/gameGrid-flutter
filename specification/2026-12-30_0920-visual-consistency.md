# S167 Visual consistency: admin selection, chips, avatars, primary buttons

**Status:** Approved | **Release:** v0.9.3 Polish after the v0.9.2 test | **ID:** S167

**Depends on:** `2026-12-29_1500-ui-polish-after-admin-panel-review.md`

## TLDR

Small mismatches from the owner test of v0.9.2 (2026-12-29), plus one S162 review leftover. The selected admin row is blue text on an amber tint (hard to read), and the users list card stretches to the bottom of the screen. The Public and Private chips share one teal colour. A team without a logo is the SMYLE logo in lists but a blue letter circle on the match page. Create team has no icon while Create New League has a plus, and on My teams it is a full-width gold bar. The selected weekday chip in the schedule options is blue, not gold. Tonal buttons are blue only because 11 call sites pass `tonalButtonStyle`.

## Goal

The same thing looks the same everywhere, and every text stays readable.

## Non-goals

- New colours beyond the S162 gold.
- Layout of the league page (S166) or the match page and profile (S168).

## Legacy behaviour reference

S143 (admin list), S26/S73 (team avatar), S43 (match team block), S97 (My teams), S84 (schedule options), S162 (gold, `tonalButtonStyle`). NEW styling only.

## Design notes

- **Admin selection.** The selected row uses `surfaceVariant` with a 3 dp gold bar at the start and keeps `textPrimary` text; hover uses `surfaceVariant` without the bar. The list card wraps its content (no full-height card); the details panel stays beside it at the top.
- **Visibility chips.** Public: the gold tint with `onGold`-readable text and the globe icon; Private: a neutral chip (`surfaceVariant`, `textSecondary`) with the lock icon. Contrast pairs go into the palette test.
- **Avatars.** `MatchTeamBlock` uses `TeamAvatar` (the brand image fallback) instead of the letter circle, at 72 dp.
- **Create buttons.** Create team gets the add icon (`FilledButton.icon`) on the dashboard and on My teams; on My teams it is a normal-width button at the end of the heading row (as on the dashboard), not a full-width bar.
- **Selected chips.** `FilterChip` / `ChoiceChip` selected colour comes from the theme (`chipTheme.selectedColor` = gold, label `onGold`), so the weekday chips and the final-score chips match.
- **Tonal default.** The theme gives `FilledButton.tonal` the blue style by default, so call sites no longer pass `tonalButtonStyle`. If Flutter offers no separate theme slot for tonal buttons, a small `AppTonalButton` component replaces the 11 call sites; record the choice in `## Backtrack`.

## Files to create / change

| Path | Purpose |
|---|---|
| `lib/pages/admin/admin_users_tab.dart` | selection, card height |
| `lib/components/visibility_badge.dart` | public and private styles |
| `lib/pages/match/match_team_block.dart` | `TeamAvatar` |
| `lib/pages/dashboard/teams_section.dart`, `lib/pages/teams/my_teams_page.dart` | create button with icon and normal width |
| `lib/design/theme_components.dart`, `lib/design/palette.dart`, `lib/design/tokens.dart` | chip theme, chip colours, tonal default |
| `lib/design/tonal_button_style.dart` and its 11 call sites | removed or replaced per the design note |

## Service API

None.

## Controller API

None.

## l10n keys

None.

## Acceptance criteria

- [ ] The selected admin row text meets 4.5:1 on its background (palette test row); the list card ends after its last row.
- [ ] Public and Private chips differ in colour and icon; both texts meet 4.5:1.
- [ ] The match page shows the same avatar as the lists for a team without a logo.
- [ ] Create team has the add icon everywhere and is not full width on My teams.
- [ ] Selected weekday and final-score chips are gold.
- [ ] No call site passes `tonalButtonStyle`; tonal buttons are still blue (`test/design/tonal_button_style_test.dart` or its replacement).

## Tests to write

- `test/pages/admin/admin_users_tab_test.dart` (selected row colours, card height)
- `test/design/palette_test.dart` (new pairs)
- `test/pages/match/match_team_block_test.dart` (new; brand fallback)
- `test/pages/teams/my_teams_page_test.dart` (button width and icon)
- `test/design/app_theme_test.dart` (chip selected colour, tonal default)

## Open questions

None.

## Done when

The standard checklist.
