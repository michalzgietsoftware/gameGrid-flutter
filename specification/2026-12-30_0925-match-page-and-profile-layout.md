# S168 Match page and profile layout

**Status:** Done | **Release:** v0.9.3 Polish after the v0.9.2 test | **ID:** S168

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
- **Profile rail** (added by the owner on 2026-12-30: "tak, dopisz to do S168"). On a wide viewport (`ProfilePage._wide`) the 1 px `AppColors.border` outline `DecoratedBox` around the `NavigationRail` and the `VerticalDivider` after it (both from S131, commit 12de937) are removed. The rail sits on a card surface (`AppColors.surface`, `AppRadius.md`, like the league cards) that is as tall as its destinations, not the full height; the gold selected indicator stays, and an `AppSpacing.lg` gap separates the rail from the content.
- **Footer.** The version text uses `textSecondary` (4.5:1 on the backdrop's darkest stop) instead of the current faint style.
- **Public tabs.** The public league page writes `?tab=standings|schedule` like the admin league page (`context.go` with replace), and reads it on open.

## Files to create / change

| Path | Purpose |
|---|---|
| `lib/pages/match/match_centre.dart` | bigger score, one chip row |
| `lib/pages/match/match_owner_section.dart`, `lib/pages/match/match_page.dart` | centred QR card with one action row |
| `lib/pages/profile/account_section.dart` | danger zone, no user id |
| `lib/pages/profile/profile_page.dart` | wide rail on a surface card, no outline, no divider (owner, 2026-12-30) |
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

- [x] The finished score is visibly larger than the team names, and three set chips sit in one row at 1100 dp.
- [x] The owner QR block is centred with Copy link, Download QR and Print QR in one row under the QR.
- [x] Delete account is a red text button under a "Danger zone" heading at the end of the account section; no user id is shown.
- [x] On a wide viewport the profile rail has no outline and no divider, sits on a surface card that ends after its last destination, and the content starts beside it (owner, 2026-12-30).
- [x] The footer version meets 4.5:1 against the darkest backdrop stop (palette test or widget test).
- [x] Switching tabs on the public league page updates `?tab=`, and opening that URL opens that tab.
- [x] The S51 overflow sweep passes.

## Tests to write

- `test/pages/match/match_centre_test.dart` (new), `test/pages/match/match_page_test.dart`, `test/pages/match/match_page_qr_actions_test.dart`
- `test/pages/profile/profile_page_test.dart` (danger zone, no user id; wide rail: no outlined `DecoratedBox` or `VerticalDivider`, the rail card is shorter than the page; owner, 2026-12-30)
- `test/components/version_footer_test.dart`
- `test/pages/public/public_league_page_test.dart` (`?tab=`)

## Open questions

- Q-S168-1: keep the user id for support requests? Default: removed from the page.

## Done when

The standard checklist.

## Backtrack

- Score size: the theme's type scale is non-standard (`displaySmall` 20 sp equals `headlineMedium`, `displayLarge` 28 sp is the biggest), so `displaySmall` would not enlarge the score. The finished score uses `displayLarge` ("or larger" in the design note). The live big score (sets won) is unchanged.
- Chip row: the centre column was capped at 144 dp, which forced a 2 + 1 wrap. `match_page.dart` now caps it at 288 dp on wide viewports (`isWide`, >= 840 dp; five 52 dp chips and four gaps need 276 dp, so a 3:2 match also sits in one row) and keeps 144 dp on narrow ones, so the 320 dp layout and its tests are unchanged.
- `QrActions` (`lib/components/qr_actions.dart`, not in the Files table) got a `leading` list so Copy link, Download QR and Print QR share one `Wrap` (centred) and one busy runner; `leading` stays when the platform cannot download. `MatchOwnerSection`'s `_SpectatorCode` and `_ShareLink` became one `_SpectatorCard` (a `Card`); a private league shows the hint under the QR, an archived league shows the bare code.
- Footer: the version text moved from `textSecondary` to `textPrimary` (`lib/components/version_footer.dart`). At the bottom centre the backdrop swoosh lowers `textSecondary` below 4.5:1 (about 3.25:1 in dark, 4.19:1 in light). `test/components/version_footer_test.dart` takes the minimum ratio over both gradient stops, the panel and both swoosh blends of each palette. The policy link beside it keeps its button colour.
- Danger zone: `AccountSection` shows the email only; the new `DangerZone` widget (same file) sits last in the profile page's account section, after `RefereeSection`, so the Withdraw referee role button is not read as part of it.
- Public tabs: `lib/router/routes.dart` (not in the Files table) gained `enum PublicLeagueTab` and `Routes.publicLeagueTabPath`; the page owns a `TabController` instead of `DefaultTabController`.
- `profileUserId` stays in both ARB files (now unused) so no key is removed; Q-S168-1 takes its default (user id removed from the page).
- Profile rail: `NavigationRail` gets a transparent background on the `AppColors.surface` card, so the card colour shows; the row aligns to the top so the card is not stretched.
- The referee code and the Cancel live match button in `MatchOwnerSection` are centred too, with the spectator card (one centred owner block); the referee code sits in its own Wrap under the card.
- Profile rail height: `NavigationRail` fills the loose height of its parent, so the rail sits in an `IntrinsicHeight` and the card ends after its last destination.
