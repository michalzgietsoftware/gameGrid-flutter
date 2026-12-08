# S45 Public league page: standings and schedule (NEW)

**Status:** Done | **Release:** v0.6.0 Public pages | **ID:** S45

**Depends on:** `2026-12-06_1215-standings-table-ui.md`, `2026-12-06_1225-public-match-service-and-anon-access.md`

## TLDR

NEW screen (no legacy equivalent, Q-02), IN SCOPE (decided 2026-12-06): small read-only page with standings and match list of an `is_public` league for anyone, at `/public/leagues/:leagueId`. Reuses `StandingsTable` and a read-only schedule list. Private or unknown -> 404. Link previews come from S68.

## Goal

Deliver the 'public leagues' promise of the old roadmap that was never implemented as a page.

## Non-goals

- No editing; no team pages (Backlog).
- No indexing/SEO work in this spec: previews are S68 (decision S47).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- Q-02, DB-RLS visibility matrix (anon SELECT on public leagues, their teams and matches), README ('Public leagues feature').

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/public/public_league_page.dart` | create | tabs Standings / Schedule read-only |
| `lib/controllers/public_league_controller.dart` | create | league (public read) + reuse `StandingsController`, `ScheduleListController` |
| `lib/services/league_service.dart` | change | `getPublic(String leagueId)` (no user filter; requires `is_public`) |
| `lib/router/routes.dart` | change | `publicLeague` |
| `lib/pages/league/match_row.dart` | change | read-only variant |

## Service API

`LeagueService.getPublic(String leagueId) -> Future<Result<League>>` (see Backtrack).

## Controller API

`PublicLeagueController(LeagueService, TeamService, MatchService, leagueId, {currentUserId})`: `load()`, `league`, `isNotFound`, `isOwner`, plus the `standings` and `schedule` controllers it owns (see Backtrack).

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `publicLeagueOpenAdmin` | Open in admin | Otwórz w panelu |
| `publicLeagueReadOnly` | Read-only view | Widok tylko do odczytu |

## Design notes

**Decision (2026-12-06, owner):** the public league page is in scope for v0.6.0: standings and match list only, read-only, public leagues only. Record: `docs/decisions/0004-public-league-page-in-scope.md`.

## Acceptance criteria

- [x] Anonymous user can open a public league; standings equal the owner's view; no action buttons rendered.
- [x] Non-public league -> `NotFound` page (verify by explicit `is_public` check in addition to RLS).
- [x] Links to match pages (`/matches/:id`).
- [x] Owner opening the public URL sees the same read-only page with an 'Open in admin' link.

## Tests to write

- `test/controllers/public_league_controller_test.dart`: public ok, private not found
- `test/pages/public/public_league_page_test.dart`: no mutation widgets present

## Open questions

None. Resolved 2026-12-06: in scope, after the hosting decision (S47, now decided). The standings read uses the client-side calculation (S38). Q-06 (the old view leaking private standings) is closed by the squashed migrations: `league_standings` is `security_invoker`, covered by `supabase/tests/standings.test.sql`.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only (not yet: the change is uncommitted on `dev`)

## Backtrack

- **Service API and Controller API.** Both sections said "None in this spec", but the Files table lists `getPublic` and the controller. Added `LeagueService.getPublic(leagueId)` (no user filter, explicit `is_public` check, private, unknown and malformed ids are NotFound) and `lib/controllers/public_league_controller.dart`, as the Files table says.
- **Extra files.** `lib/router/auth_guard.dart` (`/public/` added to the always-open prefixes and its table tests), `lib/router/app_router.dart` (route builder), `lib/pages/league/schedule_tab.dart` (a `readOnly` flag passed to the rows), `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` and the regenerated `lib/l10n/generated/` files, `test/fakes/fake_league_service.dart` (`getPublic`), and the matching router and `match_row` tests. None of them is in the Files table; the route, guard and l10n changes follow from the TLDR and the l10n section.
- **`MatchRow` read-only variant.** Implemented as a `readOnly` parameter on `MatchRow` and `ScheduleTab`. In read-only mode the match arrow is always shown, even when `flags.detailPages` is off, because the public page's links must not depend on the S43 flag. The normal rule is unchanged.
- **Tabs and loading.** The public page's tabs are not in the URL (no `?tab=`), and the standings and schedule are loaded together with the league, not on tab entry. The spec does not name either.
- **"Standings equal the owner's view".** Verified by construction (the page reuses `StandingsController` and `StandingsTable`, the same as the league page) and by a visitor test that checks the team order and the table. There is no side-by-side test against the owner page.
- **Test placement.** `getPublic` tests are in `test/services/supabase_league_public_test.dart`, a separate file, not appended to `supabase_league_service_test.dart`. Owner and visitor page tests share `test/pages/public/public_league_page_test.dart`.


Recorded in owner feedback (2026-12-08, items 1 and 2):

- **No back overlay on the public league page.** The page has no `backPath`, also when it is reached from the match page (`/matches/:id`, which pushes it). The page cannot know its origin, and the owner asked for no overlay unless it is reached from the match page. Consequence: a visitor who opened it from a match has no in-app back button (the browser back returns to the match page). There is no top-bar back either (S17 backtrack item 16). Open for the owner: give the match-page push a different origin marker, or accept the browser back.
- **Owner link stays owner-only.** `Open in admin` (`/leagues/:id`, push) is shown only when `controller.isOwner`. The page itself has no protected link for a visitor.
- **Protected links audit.** The public league page reuses `StandingsTab` and `ScheduleTab` (read-only): its only links are the match arrows (`/matches/:id`, public). No link to `/leagues/*` for a visitor (see S43 backtrack).
- **Route test.** `test/router/public_access_router_test.dart` (new) mounts the real router and guard for a signed-out and an unknown session: `/public/leagues/:id` renders the page, no redirect.
