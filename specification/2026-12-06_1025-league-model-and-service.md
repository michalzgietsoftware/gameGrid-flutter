# S18 League model and LeagueService

**Status:** Draft | **Release:** v0.3.0 Leagues | **ID:** S18

**Depends on:** `2026-12-06_0920-service-fake-pattern-and-test-harness.md`, `2026-12-06_0945-auth-service-and-session-controller.md`

## TLDR

`League` model, `LeagueStatus` enum, `LeagueService` (list own non-archived leagues, get one, create, archive, delete) over PostgREST, and its fake. Every owner-scoped query keeps the explicit `user_id` filter because RLS also exposes other users' public leagues to authenticated users.

## Goal

The data layer for leagues with identical query semantics to the old services.

## Non-goals

- No UI.
- No lifecycle rule evaluation (S22) and no version handling (S24).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- API-LEAGUE-LIST, API-LEAGUE-CREATE, API-LEAGUE-GET, API-LEAGUE-DELETE, API-LEAGUE-ARCHIVE, DB-RLS visibility matrix, `reference-code/services/leagues.service.ts`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/league.dart` | create | `League`, `LeagueStatus {planned, started, finished}`, `fromJson/toJson`, `copyWith` |
| `lib/models/league_summary.dart` | create | list projection (id, name, seasonName, createdAt, status, startDate, isPublic) |
| `lib/services/league_service.dart` | create | interface |
| `lib/services/supabase/supabase_league_service.dart` | create | implementation |
| `test/fakes/fake_league_service.dart` | create | in-memory fake |

## Service API

```dart
abstract class LeagueService {
  Future<Result<GroupedLeagues>> listMine();           // {planned, started, finished}, non archived
  Future<Result<League>> getMine(String leagueId);
  Future<Result<League>> create(CreateLeagueInput input);
  Future<Result<void>> archive(String leagueId);
  Future<Result<void>> delete(String leagueId);
}
class CreateLeagueInput { String name, seasonName; DateTime startDate; bool isPublic; }
```

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] `listMine` selects `id, name, season_name, created_at, status, start_date, is_public` with `.eq('user_id', me).filter('archived_at','is',null).order('created_at', ascending: false)` and groups by status.
- [ ] `getMine(id)` selects `*` with `.eq('id', id).eq('user_id', me).single()`; no row -> `NotFound`.
- [ ] `create` inserts `name, season_name, start_date, is_public, user_id, created_by, updated_by` (all three user columns = current user).
- [ ] `archive` sets `archived_at = now()` (state rule is enforced by the caller, S23); `delete` deletes by `id` + `user_id`.
- [ ] Model parses `status` strings `PLANNED|STARTED|FINISHED` and unknown values to a safe `planned` fallback is NOT allowed: unknown value throws `FormatException` caught by the mapper as `Unknown`.

## Tests to write

- `test/models/league_test.dart`: json round trip, status parsing
- `test/services/supabase_league_service_test.dart`: query shape with a mocked `SupabaseClient` builder chain (mocktail), error mapping

## Open questions

- The old service set `created_by`/`updated_by` explicitly; the audit trigger may also fill them. Verify on the live schema and drop the duplication if the trigger owns it.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
