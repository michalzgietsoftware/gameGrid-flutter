# S166 League page declutter

**Status:** Done | **Release:** v0.9.3 Polish after the v0.9.2 test | **ID:** S166

**Depends on:** `2026-12-29_1500-ui-polish-after-admin-panel-review.md`

## TLDR

In the owner test of v0.9.2 (2026-12-29) the league page felt heavy. A public league shows four filled share buttons (Copy link, Display QR, Download QR, Print QR) next to Add team and Generate schedule. The header takes about 350 px before the tabs. A planned league shows two boxes that say the same thing ("Teams: 0 of 4" and "At least 4 teams are required (0/4)"). The match row actions are bare icons (whistle, plus, arrow). Each team is a tall card with two text buttons. This spec cuts the noise without removing any action.

## Goal

The league page shows one clear primary action per tab and reaches the tabs sooner.

## Non-goals

- New actions or new data.
- The match page and the dashboard (S167, S168).
- Narrow-layout changes beyond keeping the 320 dp sweep green.

## Legacy behaviour reference

S115/S116 (share toolbar), S132 (start readiness notice), S32 (min-teams box), S33/S43/S64 (match row), S26/S98 (team card). NEW layout only.

## Design notes

- **Share.** One `Share` button (outlined, share icon) replaces the four buttons; it opens the existing `showQrDialog` extended with a Copy link button, so the dialog holds Copy link, the QR, Download QR and Print QR. The dialog gets a maximum width (about 480 dp) instead of spanning the screen.
- **Header.** Name and status badge on one line; season, visibility chip and dates on one compact line (`2027 · Public · Starts Dec 29, 2026`); the public switch and its explanation in one row with the switch label as the only text (the explanation becomes its subtitle, one line). Target: tabs start within about 220 dp on a 1100 dp wide viewport.
- **One readiness box.** While `StartReadinessNotice` shows, the Teams tab does not show the `scheduleMinTeams` box; after the start date (no notice) the box stays as today.
- **Match row.** The add or edit result action becomes a labelled text button (`Add result` / `Edit result`, the existing l10n labels); the referee action keeps its icon with the tooltip; the arrow to the match page stays. On narrow widths the labels may collapse to icons with tooltips.
- **Team list.** A team is a compact row (avatar, name, link badge) with a trailing overflow menu (`Edit`, `Delete`, `Unlink team`, `Cancel request`, `Renew invitation` as they apply) instead of a card with text buttons. Disabled entries keep their reason as the menu item's subtitle.
- **Toolbar weight.** Generate schedule becomes an outlined button; Add team stays the gold primary.

## Files to create / change

| Path | Purpose |
|---|---|
| `lib/pages/league/league_share_section.dart` | one Share button |
| `lib/components/qr_dialog.dart` | Copy link in the dialog, max width |
| `lib/pages/league/league_header.dart` | compact header |
| `lib/pages/league/schedule_generate_section.dart` | no min-teams box while the readiness notice shows; outlined Generate schedule |
| `lib/pages/league/match_row.dart` | labelled result action |
| `lib/pages/league/team_card.dart` | compact row with overflow menu |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | `shareLeague`, `teamActions` |

## Service API

None.

## Controller API

None.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `shareLeague` | Share | Udostępnij |
| `teamActions` | Team actions | Akcje drużyny |

## Acceptance criteria

- [x] A public league shows one Share button; its dialog offers Copy link, the QR, Download QR (when supported) and Print QR (when supported).
- [x] The QR dialog is at most about 480 dp wide on desktop.
- [x] On a 1100 dp viewport the tab bar starts within about 220 dp of the content top for a planned league with the readiness notice.
- [x] A planned league before its start shows one readiness box, not two.
- [x] Match rows show `Add result` / `Edit result` as text on wide viewports.
- [x] Team rows expose every former action through the overflow menu; the e2e identifiers (`team-name`, `add-team-button`, `generate-schedule-button`, `match-row`) still work.
- [x] The S51 overflow sweep (320 dp, text scale 2, EN and PL) passes.

## Tests to write

- `test/pages/league/league_share_link_test.dart`, `test/components/qr_dialog_test.dart`
- `test/pages/league/league_header_visibility_test.dart` (compact line)
- `test/pages/league/teams_tab_schedule_button_test.dart` (one readiness box)
- `test/pages/league/match_row_test.dart` (labelled action)
- `test/pages/league/team_card_test.dart` (menu items per link state)
- `test/a11y/overflow_sweep_test.dart` stays green

## Open questions

- Q-S166-1: should Share also exist on a private league (Copy link only, with the private hint)? Default: no, the private hint stays as today.

## Done when

The standard checklist; the e2e suite passes.

## Backtrack

- Extra files beyond the Files table: `lib/pages/league/teams_tab.dart` and `lib/pages/league/league_detail_page.dart` (a `readinessNoticeShown` flag, computed on the page from `StartReadiness.isWaiting` and the lifecycle flag, reaches `ScheduleGenerateSection` through `TeamsTab`, so the min-teams box can hide while the header notice shows), `lib/pages/league/start_readiness_notice.dart` (smaller padding, the two facts in one wrapping line, needed for the 220 dp target), and `test/helpers/team_menu.dart` (shared test helper for the team overflow menu).
- `showQrDialog` gets an optional `copyLinkLabel`; null leaves the Copy link button out, so the referee QR dialog (`staff_link_dialog.dart`) is unchanged. The width limit is the exported constant `qrDialogMaxWidth = 480`.
- Header layout depends on width: from `AppLayout.wideBreakpoint` (840 dp) season, visibility badge and all dates share one wrapping line, the start-date edit icon is compact (40 dp) and the visibility switch and the share control sit in one row. Narrower, they stack in short lines (season and badge; start date; created and finished). A single wrapping line failed the S51 text-contrast check at 360 dp (the checker misreads text that crosses the edge of the backdrop panel), and the 48 dp tap target of the edit icon is kept on narrow screens. The "Created" date stays (existing tests and the legacy header show it); the spec's example line (`2027 · Public · Starts Dec 29, 2026`) omits it.
- The wide match row action is a `TextButton.icon` wrapped in `ExcludeSemantics`: the whole row is already the screen reader button with the same label, so the text button is not a second semantic node.
- The min-teams box is hidden only while the readiness notice shows (start date reached, league waiting). Before the start date the notice does not exist, so the box stays: the acceptance line "one readiness box before its start" is read as "never both at once".
- Tests: the existing tests of the removed buttons (Copy link, Display QR row; Edit and Delete text buttons; Generate schedule as a FilledButton) were rewritten for the Share dialog, the team overflow menu and the outlined button.
