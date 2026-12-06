# S45 Public league page: standings and schedule (NEW)

**Status:** Approved | **Release:** v0.6.0 Public pages | **ID:** S45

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

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `publicLeagueOpenAdmin` | Open in admin | Otwórz w panelu |
| `publicLeagueReadOnly` | Read-only view | Widok tylko do odczytu |

## Design notes

**Decision (2026-12-06, owner):** the public league page is in scope for v0.6.0: standings and match list only, read-only, public leagues only. Record: `docs/decisions/0004-public-league-page-in-scope.md`.

## Acceptance criteria

- [ ] Anonymous user can open a public league; standings equal the owner's view; no action buttons rendered.
- [ ] Non-public league -> `NotFound` page (verify by explicit `is_public` check in addition to RLS).
- [ ] Links to match pages (`/matches/:id`).
- [ ] Owner opening the public URL sees the same read-only page with an 'Open in admin' link.

## Tests to write

- `test/controllers/public_league_controller_test.dart`: public ok, private not found
- `test/pages/public/public_league_page_test.dart`: no mutation widgets present

## Open questions

None. Resolved 2026-12-06: in scope, after the hosting decision (S47, now decided). The standings read uses the client-side calculation (S38). Q-06 (the old view leaking private standings) is closed by the squashed migrations: `league_standings` is `security_invoker`, covered by `supabase/tests/standings.test.sql`.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
