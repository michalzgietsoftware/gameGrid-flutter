# S18 League model and LeagueService

**Status:** Done | **Release:** v0.3.0 Leagues | **ID:** S18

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

- [x] `listMine` selects `id, name, season_name, created_at, status, start_date, is_public` with `.eq('user_id', me).filter('archived_at','is',null).order('created_at', ascending: false)` and groups by status.
- [x] `getMine(id)` selects `*` with `.eq('id', id).eq('user_id', me).single()`; no row -> `NotFound`.
- [x] `create` inserts `name, season_name, start_date, is_public, user_id, created_by, updated_by` (all three user columns = current user).
- [x] `archive` sets `archived_at = now()` (state rule is enforced by the caller, S23); `delete` deletes by `id` + `user_id`.
- [x] Model parses `status` strings `PLANNED|STARTED|FINISHED` and unknown values to a safe `planned` fallback is NOT allowed: unknown value throws `FormatException` caught by the mapper as `Unknown`.

## Tests to write

- `test/models/league_test.dart`: json round trip, status parsing
- `test/services/supabase_league_service_test.dart`: query shape with a mocked `SupabaseClient` builder chain (mocktail), error mapping

## Open questions

- The old service set `created_by`/`updated_by` explicitly; the audit trigger may also fill them. Verify on the live schema and drop the duplication if the trigger owns it.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One commit for this spec only (branch dev, no PRs)

## Backtrack

1. **Open question answered (audit columns).** `20260101000100_functions_triggers_views.sql` (`handle_audit_fields`, trigger `trigger_set_audit_fields` on `leagues`, BEFORE INSERT OR UPDATE) overwrites `created_by` and `updated_by` with `auth.uid()` for authenticated callers, and only requires caller-supplied values when there is no `auth.uid()`. The trigger therefore owns these columns for app writes. `create` still sends `created_by` and `updated_by` (spec), so the row is complete even without the trigger. Dropping them from the payload is a possible later cleanup, not done here.
2. **`start_date` format.** The implementation brief said "date only, yyyy-MM-dd, as the legacy service did". The legacy service did not: `docs/legacy/behaviour-inventory.md` (DLG-CREATE-LEAGUE) and `docs/legacy/reference-code/validators.ts` send an ISO 8601 datetime (the time is forced to 18:00 local in the UI). The column is `timestamptz`. `create` sends `startDate.toUtc().toIso8601String()`, so a local DateTime is sent as the same instant in UTC.
3. **Where the types live.** `GroupedLeagues` is in `lib/models/league_summary.dart` (next to `LeagueSummary`, which it groups). `CreateLeagueInput` is in `lib/services/league_service.dart` next to the interface. Neither is in the spec's files table.
4. **Owner id source.** `SupabaseLeagueService` takes `String? Function() currentUserId` instead of `AuthService`, so it depends on one function and not on the auth interface. Wiring is left to the app dependencies (no UI in this spec). No user gives `Unauthenticated` without a query.
5. **Test strategy.** The spec asked for mocktail mocks of the builder chain. PostgREST builders are concrete classes that are awaited as futures, so mocks cannot assert the query string. `package:http` is only a transitive dependency (not re-exported by supabase_flutter), so a fake `http.Client` would break `depend_on_referenced_packages`. `test/services/supabase_league_service_test.dart` therefore runs the real `SupabaseClient` against a loopback `HttpServer` stub that records method, path, query, Prefer, and JSON body. No new dependency was added.
6. **Query details seen in the real client.** The select list is sent without spaces (`id,name,...`). postgrest-dart appends the default `.nullslast` modifier to `order`, so the test asserts `created_at.desc.nullslast`. The order intent (newest first) is unchanged.
7. **Model scope.** `League` carries the columns the app needs (including `version`, `finishedAt`, `archivedAt`). It does not carry `created_by` and `updated_by`; `fromJson` ignores them if the select returns them (`getMine` uses `select *`).
- (S21 follow-up) `getMine`, `archive` and `delete` map PostgREST `22P02` (malformed uuid id) to `NotFound`, not `Unknown`. The mapper is unchanged; see S21 Backtrack item 10.
