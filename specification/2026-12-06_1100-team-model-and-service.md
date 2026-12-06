# S25 Team model and TeamService

**Status:** Draft | **Release:** v0.4.0 Teams & Schedule | **ID:** S25

**Depends on:** `2026-12-06_1025-league-model-and-service.md`

## TLDR

`Team` model and `TeamService`: list by league (ordered by name), add (with duplicate-name check), update (name/logo), and 'delete' implemented as anonymisation (`name = '[Deleted Team] <old>'`, `logo_url = null`). Plus fake.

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
  Future<Result<void>> anonymizeDelete(Team team);
}
```

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [ ] `list(leagueId)`: `teams.select().eq('league_id').order('name')`.
- [ ] `add`: duplicate check by exact `name` within league (`maybeSingle`), then insert; duplicate -> `Conflict(duplicateTeamName)`.
- [ ] `update(teamId, {name?, logoUrl?})`: at least one field required else `Validation`; duplicate check excludes the team itself.
- [ ] `anonymizeDelete(team)` updates name and nulls the logo; never issues a SQL DELETE.
- [ ] Service does not check league status; the controller consults `LeagueRules` (S22).

## Tests to write

- `test/services/supabase_team_service_test.dart`: query shapes, duplicate handling
- `test/models/team_test.dart`: json

## Open questions

- Duplicate check is not atomic (no unique index); concurrent adds can duplicate. Recommended backend follow-up: unique index on `(league_id, lower(name))` (needs data check first). Not part of parity.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
