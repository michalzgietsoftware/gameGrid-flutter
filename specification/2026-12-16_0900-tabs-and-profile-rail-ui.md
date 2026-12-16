# S131 Tab bars without a background and a fixed profile rail

**Status:** Draft | **Release:** v0.8.1 Teams core | **ID:** S131

**Depends on:** `2026-12-06_1015-profile-screen-and-change-password.md`

## TLDR

Owner review of the production build (2026-12-16): the tab bars and the profile side rail are filled with a dark surface that clashes with the page background, the profile rail changes width when another section is chosen, and the Members tab buttons touch the tab bar.

## Goal

Tab bars and the profile rail show the page background and are outlined by a border. The profile rail has a fixed width. The Members action buttons have the same distance from the tab bar as the league header has from the top.

## Non-goals

- No change to tab content, routes, controllers or l10n.
- No new colours: the border uses an existing divider/outline token.

## Behaviour

- `PinnedTabBarDelegate` (used by the league detail page and the public league page) no longer paints a fill. The `ColoredBox` is replaced by a border around the tab bar (1 px, existing outline/divider token, `AppRadius` corners). The indicator and tab text are unchanged.
- Profile page, wide layout: `NavigationRail` background is transparent (set in `AppThemeComponents.navigationRail`, which the profile page is the only user of) and the rail is outlined by a border. The rail has one fixed width for all sections (wide enough for the longest label in EN and PL at the default text scale; labels wrap or ellipsise instead of widening it). The divider between the rail and the content stays.
- Members tab: the row with `Invite` and `Add member` has a top padding of `AppSpacing.md`, the same as the league header's top padding.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/components/pinned_tab_bar_delegate.dart` | change | border instead of fill |
| `lib/design/theme_components.dart` | change | transparent rail |
| `lib/pages/profile/profile_page.dart` | change | fixed width, border |
| `lib/pages/league/members_tab.dart` | change | top padding of the action row |
| `test/` mirrors of the above | change | width stays equal across sections, no `ColoredBox` fill behind the tabs, padding |
| `lib/components/CLAUDE.md`, `lib/pages/CLAUDE.md` | change | only if a file map line changes |

## Acceptance criteria

- [ ] No filled background behind the league tabs (league detail and public league) or the profile rail; a border outlines them in light and dark theme.
- [ ] The profile rail width is identical for every section (widget test measures it for each section, EN and PL).
- [ ] The Members action row is `AppSpacing.md` below the tab bar (widget test).
- [ ] The overflow sweep and existing tab tests still pass; `flutter analyze` and `dart format` clean.

## Backtrack

- None yet. Known trade-off: without a fill the pinned tab bar no longer hides content scrolled beneath it (S51 reason for the fill); check on a phone-width scroll and record the result here.

## Done when

- [ ] Acceptance criteria above all checked; roadmap row Done
- [ ] One PR for this spec only
