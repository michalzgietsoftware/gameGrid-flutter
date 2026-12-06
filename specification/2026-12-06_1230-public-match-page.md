# S43 Public match page

**Status:** Draft | **Release:** v0.6.0 Public pages | **ID:** S43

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

- [ ] Anonymous visitor of a public league's match sees the page; private league -> 404 page; unknown id -> 404 page.
- [ ] League link goes to `/leagues/:id` (signed-out visitors are sent to login by the guard, as before: old `/leagues/:id` was protected).
- [ ] FINISHED shows `H:A` and set chips `25:20`; otherwise long localised date-time and status text.
- [ ] Team without logo shows the first letter in a circle.
- [ ] Browser tab/title 'Match: <home> vs <away>' (web).

## Tests to write

- `test/controllers/match_detail_controller_test.dart`: owner flag, not found
- `test/pages/match/match_page_test.dart`: finished vs scheduled rendering, 404 on private

## Open questions

- Old production hid the schedule's arrow link (`match.detailPages` off) though the page worked. Covered by S08 decision.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
