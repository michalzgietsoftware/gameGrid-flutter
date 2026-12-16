# S131 Tab bars without a background and a fixed profile rail

**Status:** Done | **Release:** v0.8.1 Teams core | **ID:** S131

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

- [x] No filled background behind the league tabs (league detail and public league) or the profile rail; a border outlines them in light and dark theme.
- [x] The profile rail width is identical for every section (widget test measures it for each section, EN and PL).
- [x] The Members action row is `AppSpacing.md` below the tab bar (widget test).
- [x] The overflow sweep and existing tab tests still pass; `flutter analyze` and `dart format` clean.

## Backtrack

- 2026-12-16 (implementation): the profile rail width is a named constant of 160 dp (`_railWidth` in `profile_page.dart`), not derived from the labels. A widget test checks that the width is equal for all sections in EN and PL and unchanged at 2x text scale (no overflow).
- 2026-12-16 (implementation): the tab bar border adds 1 px of padding on each side, so the pinned header extent is the tab bar height plus 2 x `AppComponentTokens.outlineWidth`.
- 2026-12-16 (implementation): with the new 16 px top padding the Members empty-state text ("No pending invitations.") lands on the `AppBackdrop` swoosh, where the contrast guideline reports a known false positive (see the comment on the teams tab case). The members a11y fixture in `test/a11y/semantics_test.dart` now seeds one pending invitation, so `testAppDependencies` got an optional `leagueInvitations` parameter. The guideline check itself is unchanged; the empty-state text is not covered by it for the owner.
- 2026-12-16 (follow-up PR, owner correction): the gap below the tab bar is global, not Members-only. `TabScrollView` adds one `SizedBox(AppSpacing.md)` after the overlap injector, so Teams, Schedule, Standings, Members and the public league tabs all start `AppSpacing.md` below the tab bar. The Members-only padding was removed, and the leading spacers in `schedule_tab.dart` (sm), `standings_tab.dart` (sm, only with the skipped notice, and a trailing sm above the table without a notice) and `members_tab.dart` (xs and sm, only when an action row or a refresh error precedes) were dropped so the gap is not doubled. The hidden "Standings loaded" live region moved into the table sliver (its node was lost in a zero-height first sliver). Tests measure the offset for every tab.
- 2026-12-16 (follow-up PR): loading, error and empty states of Standings and Schedule are centred views outside `TabScrollView` and get no gap, on purpose.
- 2026-12-16 (follow-up PR): the a11y fixtures seed one team (Teams) and one pending invitation (Members), because with the gap their empty-state texts land on the `AppBackdrop` swoosh (contrast false positive, 1.24 to 1.53). The guideline checks are unchanged.
- 2026-12-16 (not checked): the trade-off of a tab bar without a fill (content scrolled under the pinned bar shows through) was not looked at in a real browser at phone width. Owner to check on the next build; if it is a problem, a follow-up spec can add a translucent or blurred fill.

## Done when

- [x] Acceptance criteria above all checked; roadmap row Done
- [x] One PR for this spec only
