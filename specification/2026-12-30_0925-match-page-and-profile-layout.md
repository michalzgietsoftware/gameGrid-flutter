# S168 Match page and profile layout

**Status:** Approved | **Release:** v0.9.3 Polish after the v0.9.2 test | **ID:** S168

**Depends on:** `2026-12-30_0915-league-page-declutter.md`, `2026-12-30_0920-visual-consistency.md`

## TLDR

From the owner test of v0.9.2 (2026-12-29). On the match page the final score is small, the set chips wrap 2 + 1, and the owner's QR block sits at the left edge with Copy link floating beside it and the QR buttons stacked under it. On the profile, Delete account is the most visible button of the account section, and the raw user id takes a line no user needs. The version in the footer is hard to read. Tabs on the public league page do not update the address.

## Goal

The match page reads as a scoreboard first; the profile does not invite a destructive action; small readability fixes.

## Non-goals

- Live match view (S86 unchanged).
- Account deletion flow itself (S134 unchanged).

## Legacy behaviour reference

S43/S44/S86/S88 (match page, owner QR), S16/S134 (profile, delete account), S81 (footer version), S45 (public league page). NEW layout only.

## Design notes

- **Score.** The finished score uses `displaySmall` (or the theme's next size up) and the set chips sit in one row that wraps only when it must.
- **Owner QR.** The owner block is one centred card: the QR with its caption, then one row of actions (Copy link, Download QR, Print QR) under it, using the S166 dialog pattern where it fits.
- **Profile.** Delete account moves to a "Danger zone" block at the end of the account section as a red text button; the user id line is removed from the visible page (kept as a selectable value only if support needs it: default removed).
- **Footer.** The version text uses `textSecondary` (4.5:1 on the backdrop's darkest stop) instead of the current faint style.
- **Public tabs.** The public league page writes `?tab=standings|schedule` like the admin league page (`context.go` with replace), and reads it on open.

## Files to create / change

| Path | Purpose |
|---|---|
| `lib/pages/match/match_centre.dart` | bigger score, one chip row |
| `lib/pages/match/match_owner_section.dart`, `lib/pages/match/match_page.dart` | centred QR card with one action row |
| `lib/pages/profile/account_section.dart` | danger zone, no user id |
| `lib/components/version_footer.dart` | readable version text |
| `lib/pages/public/public_league_page.dart`, `lib/router/app_router.dart` | `?tab=` on the public page |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | `profileDangerZone` |

## Service API

None.

## Controller API

None.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `profileDangerZone` | Danger zone | Strefa zagrożenia |

## Acceptance criteria

- [ ] The finished score is visibly larger than the team names, and three set chips sit in one row at 1100 dp.
- [ ] The owner QR block is centred with Copy link, Download QR and Print QR in one row under the QR.
- [ ] Delete account is a red text button under a "Danger zone" heading at the end of the account section; no user id is shown.
- [ ] The footer version meets 4.5:1 against the darkest backdrop stop (palette test or widget test).
- [ ] Switching tabs on the public league page updates `?tab=`, and opening that URL opens that tab.
- [ ] The S51 overflow sweep passes.

## Tests to write

- `test/pages/match/match_centre_test.dart` (new), `test/pages/match/match_page_test.dart`, `test/pages/match/match_page_qr_actions_test.dart`
- `test/pages/profile/profile_page_test.dart` (danger zone, no user id)
- `test/components/version_footer_test.dart`
- `test/pages/public/public_league_page_test.dart` (`?tab=`)

## Open questions

- Q-S168-1: keep the user id for support requests? Default: removed from the page.

## Done when

The standard checklist.
