# S43 Public match page

**Status:** Done | **Release:** v0.6.0 Public pages | **ID:** S43

**Depends on:** `2026-12-06_1225-public-match-service-and-anon-access.md`, `2026-12-06_0925-router-skeleton-and-route-table.md`

## TLDR

`/matches/:matchId` screen: league link, team blocks (logo or initial), centre shows score and set chips for FINISHED or date/time and 'SCHEDULED' otherwise. Reachable without login. Adds the arrow link from schedule rows when `flags.detailPages`.

## Goal

Parity with SCR-MATCH (display part).

## Non-goals

- QR (S44).
- SEO/meta tags (S68, per decision S47).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-MATCH, `MatchHeader.tsx`, TAB-SCHEDULE arrow link.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/match/match_page.dart` | create | view |
| `lib/controllers/match_detail_controller.dart` | create | load detail + `isOwner` |
| `lib/pages/league/match_row.dart` | change | arrow link behind flag |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `matchTitle` | Match: {home} vs {away} | Mecz: {home} - {away} |
| `matchStatusScheduled` | SCHEDULED | ZAPLANOWANY |
| `matchStatusFinished` | FINISHED | ZAKOŃCZONY |
| `matchLeagueLink` | {league} - {season} | {league} - {season} |

## Acceptance criteria

- [x] Anonymous visitor of a public league's match sees the page; private league -> 404 page; unknown id -> 404 page.
- [x] League link goes to `/leagues/:id` (signed-out visitors are sent to login by the guard, as before: old `/leagues/:id` was protected).
- [x] FINISHED shows `H:A` and set chips `25:20`; otherwise long localised date-time and status text.
- [x] Team without logo shows the first letter in a circle.
- [ ] Browser tab/title 'Match: <home> vs <away>' (web).

## Tests to write

- `test/controllers/match_detail_controller_test.dart`: owner flag, not found
- `test/pages/match/match_page_test.dart`: finished vs scheduled rendering, 404 on private

## Backtrack

Recorded during implementation (S43, round 1):

- Files: `lib/pages/match/match_team_block.dart` added (not in the table). `TeamAvatar` falls back to the brand image, not to an initial, so the match page has its own block widget (72 dp logo or initial circle; a failed logo load also shows the initial).
- Controller: `MatchDetailController(MatchService, matchId, {required String? Function() currentUserId})` (the spec left the viewer id open). `isOwner` is read at call time, so it follows the session without a reload. The page passes `session.user?.id`.
- Routes: `Routes.matchPath(id)` added to `lib/router/routes.dart` (the arrow link needs it). `lib/router/app_router.dart` replaces the placeholder with `MatchPage`.
- NotFound (and the 404 for a private league) returns the existing `NotFoundPage` for the whole route, not a page inside `AppScaffold`, so the 404 page is not nested in a second scaffold.
- Arrow link tooltip and semantics reuse `matchTitle` (no new l10n key; the spec table has four keys).
- Centre: the date is `DateFormat.yMMMMEEEEd` with `add_Hm` (long localised date and time).
- Acceptance 1 is covered with fakes (NotFound and the 404 page, anonymous rendering). Public and private visibility in the database is covered by the S42 stub tests, not by a browser run.
- Done-when: the micro maps are the CLAUDE.md files (there are no `AGENTS.md` files in this repo); updated for controllers, pages, router and test.
- Not verified: the web tab title (`Title` widget) was not checked in a browser; the criterion stays open. The "One PR" item is open until the owner commits.

Recorded during verifier iteration 2 (S43):

- Layout at 320 dp and text scale 2.0: the body is a `SingleChildScrollView`; the centre column is `ConstrainedBox(minWidth 96, maxWidth 144)` instead of a fixed 120 dp width; the score uses `headlineMedium` inside a `FittedBox` (scale down).
- Shared fix in `lib/components/app_top_bar.dart`: the logo is a `Flexible(FittedBox)` instead of a plain `FittedBox`. A page with a title overflowed the bar by 0.74 px at 320 dp and 2.0 (the logo was the non-flex minimum). This changes every page with a title at that size; the existing app bar and scaffold tests pass unchanged.
- Screen reader: the final score and each set chip read as `matchScoreLabel` ("2 to 1", "25 to 20"; PL "2 do 1"). This is a new key (both ARB files), a deviation from the "no new key" note above. The arrow tooltip still uses `matchTitle`.
- FINISHED with a missing score no longer shows `-:-`: the centre shows the date and time with the status label FINISHED (the database forbids this state; the page does not invent a score).
- Navigation: the league link and the schedule-row arrow use `context.push`, so the system back returns to the previous page. `Routes.backPathFor` is unchanged (it returns null for `/matches/*`, since the league id is known only after loading); the match page passes `backPath: Routes.leaguePath(league.id)` to its AppScaffold once the match is loaded, so the back overlay goes to the league.

Recorded in owner feedback (2026-12-08, items 1 and 2):

- **Back overlay and league link by ownership.** `lib/pages/match/match_page.dart` `leagueLocation(leagueId, {isOwner})`: the owner gets `Routes.leaguePath` (`/leagues/:id`), everyone else, anonymous visitors included, gets `Routes.publicLeaguePath` (`/public/leagues/:id`, S45). Both the league link and the `backPath` use it. The league link still uses `context.push`. Before this change a signed-out visitor was sent to `/login` by the guard.
- **No top-bar back.** The match page has the content overlay only (item 1 of the feedback, see the S17 backtrack item 16); the top bar has no back button.
- **Audit of protected links on `/matches/:id` for a read-only visitor.** Grep of `lib/pages/match`, `lib/pages/public`, `lib/pages/league/{match_row,standings_tab,schedule_tab,league_header}.dart`, `lib/components`: the only links are the league link (fixed), the match arrow (`/matches/:id`, public), the top bar (`/`, `/login`, `/register`, user menu for signed-in users only). No other link reaches `/leagues/*`, `/dashboard` or `/profile` for a visitor.
- **Tests.** `test/pages/match/match_page_test.dart`: anonymous, signed-in non-owner and owner league link destinations; overlay back target for visitor and owner. `test/router/public_access_router_test.dart` (new): the real `GameGridApp` with the real route table and `authRedirect`, signed-out and unknown session: `/matches/:id` and `/public/leagues/:id` render their pages with no `/login` or `/splash`, and the league link opens the public league page.
- **Push assertions.** `currentLocation(router)` does not report a pushed route in go_router 18 (the location stays `/matches/...`), so the push tests assert the destination page text.

## Open questions

- Old production hid the schedule's arrow link (`match.detailPages` off) though the page worked. Covered by S08 decision.

## Done when

- [ ] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
