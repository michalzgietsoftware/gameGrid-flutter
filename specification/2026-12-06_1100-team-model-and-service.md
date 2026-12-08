# S25 Team model and TeamService

**Status:** Done | **Release:** v0.4.0 Teams & Schedule | **ID:** S25

**Depends on:** `2026-12-06_1025-league-model-and-service.md`

## TLDR

`Team` model and `TeamService`: list by league (ordered by name), add (with duplicate-name check), update (name/logo), and 'delete' (S28: a SQL DELETE; see Backtrack). Plus fake.

## Goal

Data layer for teams with the same observable semantics as the old services.

## Non-goals

- No UI.
- No logo upload (S29).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- API-TEAM-LIST, API-TEAM-ADD, API-TEAM-PATCH, API-TEAM-DELETE, DLG-DELETE-TEAM, Q-08, `reference-code/services/teams.service.ts`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/team.dart` | create | `Team {id, leagueId, name, logoUrl}` |
| `lib/services/team_service.dart` | create | interface |
| `lib/services/supabase/supabase_team_service.dart` | create | implementation |
| `test/fakes/fake_team_service.dart` | create | fake with duplicate check |

## Service API

```dart
abstract class TeamService {
  Future<Result<List<Team>>> list(String leagueId);
  Future<Result<Team>> add(String leagueId, {required String name, String? logoUrl});
  Future<Result<Team>> update(String teamId, {String? name, String? logoUrl, bool clearLogo = false});
  Future<Result<void>> delete(Team team);
}
```

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] `list(leagueId)`: `teams.select().eq('league_id').order('name')`.
- [x] `add`: duplicate check by exact `name` within league (`maybeSingle`), then insert; duplicate -> `Conflict(duplicateTeamName)`.
- [x] `update(teamId, {name?, logoUrl?})`: at least one field required else `Validation`; duplicate check excludes the team itself.
- [x] `anonymizeDelete(team)` updates name and nulls the logo; never issues a SQL DELETE. (Superseded by S28: `delete(team)` is a SQL DELETE.)
- [x] Service does not check league status; the controller consults `LeagueRules` (S22).

## Tests to write

- `test/services/supabase_team_service_test.dart`: query shapes, duplicate handling
- `test/models/team_test.dart`: json

## Open questions

- Duplicate check is not atomic (no unique index); concurrent adds can duplicate. Recommended backend follow-up: unique index on `(league_id, lower(name))` (needs data check first). Not part of parity.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

1. **No new l10n key.** `ConflictKind.duplicateTeamName` already existed, and `app_error_message.dart` already maps it to the generic `errorConflict` text. The switch needed no new arm and no ARB change, so the spec's "no new keys" holds.
2. **Duplicate pre-checks use `limit(1)` lists, not `maybeSingle`.** postgrest-dart 2.9 re-wraps a maybeSingle error body as a status-coded `PostgrestException` (a `22P02` arrives as `code: '400'`), so a malformed id would be Unknown. The lists give the same duplicate semantics. `update` also pre-reads the team (`league_id`) with a `limit(1)` list when a name is given; this extra GET is not in the spec, and it is needed to scope the duplicate check to the league.
3. **Malformed ids are NotFound.** `list`, `add`, `update` and `delete` map `22P02` to NotFound, as S21 does for the league service. `list` with a malformed league id is therefore NotFound.
4. **`update` argument rules.** No field (`name`, `logoUrl`, `clearLogo`) is `Validation({}, null)` with no request. `clearLogo` wins over `logoUrl`.
5. **Wiring (not in the spec's file table).** `AppDependencies` gained a required `teams: TeamService` field, as `leagues` has. Changed: `lib/app_dependencies.dart`, `lib/app_bootstrap.dart` (builds `SupabaseTeamService`), `test/helpers/test_dependencies.dart` (`teams` parameter, default `FakeTeamService`), and the five test files that construct `AppDependencies` directly (`profile_page_test`, `login_page_test`, `user_menu_test`, `app_top_bar_test`, `update_password_page_test`), each passing `FakeTeamService()`.
6. **Tests against the stub server.** As in S18 Backtrack 5, the service tests run the real `SupabaseClient` on `helpers/stub_http_server.dart` and assert method, path, query, Prefer and body. `FakeTeamService` has no dedicated test; it is exercised through the consumers that will use it (S26 onward).
7. **Team model.** `Team` has `==`, `hashCode` and `toString` (as `League` does), but no `copyWith`; nothing needs it yet.
8. **Open question not changed.** The name is not trimmed or validated for emptiness (the DB column is `not null` only). Anonymising an already anonymised team prefixes again (`[Deleted Team] [Deleted Team] X`). Both are left for the teams UI spec (S26) to decide.
9. **Delete is a hard delete (owner decision 2026-12-08, S28).** The anonymising `anonymizeDelete` is replaced by `delete(team)`: SQL DELETE by id, `Ok` when one row is deleted, zero rows NotFound. The matches FK has no ON DELETE action, so a team with matches is refused by the database (23503); `error_mapper.dart` has no case for 23503, so it is `Unknown` (not `Conflict`). `SupabaseTeamService.deletedPrefix` is removed. The question in item 8 is moot: no team is renamed any more.
