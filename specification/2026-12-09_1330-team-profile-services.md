# S96 Flutter models and services for team profiles and roster

**Status:** Draft | **Release:** v0.8.1 Teams core | **ID:** S96

**Depends on:** `2026-12-09_1315-team-roster-schema.md`, `2026-12-09_1305-app-config-remote-values.md`

## TLDR

Flutter data layer for the manager side: models `TeamProfile`, `TeamPerson` (with `TeamRole` and `VolleyballPosition` enums), services `TeamProfileService` (my teams, create, update, delete, leave) and `TeamRosterService` (list, add, update, delete people), their Supabase implementations and fakes, plus pure-Dart roster rules mirroring the database constraints so the form can show errors before the write. New `ConflictKind` values for the limit and roster constraints. No UI.

## Goal

Controllers can manage teams and rosters through tested interfaces returning `Result<T>`.

## Non-goals

- No search or link calls (S98), no visibility RPCs (S102), no photos (S103).
- No UI (S97).

## Legacy behaviour reference

NEW. Same pattern as `TeamService` (S25).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/team_profile.dart` | create | `TeamProfile` (id, name, city, description, logoUrl, isPublic, myRole) with `fromJson`/`toJson` |
| `lib/models/team_person.dart` | create | `TeamPerson`, `TeamRole`, `VolleyballPosition`, `PersonGender` (wire names = SQL enum labels) |
| `lib/domain/roster_rules.dart` | create | `RosterValidation validatePerson(TeamPerson p, List<TeamPerson> others)`: same rules as S93 constraints (roles non-empty and distinct, player fields, captain, jersey 0..99 and unique, one captain, height 100..250); `bool isMinor(TeamPerson p, {required int threshold, required int currentYear})` mirrors `team_person_is_minor` |
| `lib/services/team_profile_service.dart` | create | interface |
| `lib/services/team_roster_service.dart` | create | interface |
| `lib/services/supabase/supabase_team_profile_service.dart` | create | implementation |
| `lib/services/supabase/supabase_team_roster_service.dart` | create | implementation |
| `lib/services/error_mapper.dart`, `lib/domain/app_error.dart` | change | `P0001` message `team_limit_reached` to `Conflict(teamLimitReached)`; `23505` on `team_people_jersey_unique` to `Conflict(duplicateJerseyNumber)`, on `team_people_one_captain` to `Conflict(duplicateCaptain)`; `team_roster_full`, `last_team_owner` likewise; other `23505` stay `duplicateTeamName` |
| `test/fakes/fake_team_profile_service.dart`, `test/fakes/fake_team_roster_service.dart` | create | fakes |
| `lib/services/CLAUDE.md`, `lib/models/` notes, `lib/domain/CLAUDE.md`, `test/CLAUDE.md`, `agent_docs/error-codes.md` | change | maps |

(The spec touches more than eight files because each interface needs its implementation and fake; the logic is thin. Split models + rules from the services if the verifier asks.)

## Service API

```dart
abstract class TeamProfileService {
  /// Teams the signed-in user manages, ordered by name.
  Future<Result<List<TeamProfile>>> myTeams();
  /// Creates a team; the caller becomes its owner. Limit reached is Conflict(teamLimitReached).
  Future<Result<TeamProfile>> create({required String name, String? city, String? description,
      required String declarationVersion});
  Future<Result<TeamProfile>> update(String id, {String? name, String? city, String? description,
      bool? isPublic});
  /// Owner only; cascades people and links (league entries keep their snapshot name).
  Future<Result<void>> delete(String id);
  /// Removes the caller from the team; the last owner gets Conflict(lastTeamOwner).
  Future<Result<void>> leave(String id);
}

abstract class TeamRosterService {
  Future<Result<List<TeamPerson>>> list(String teamProfileId);
  Future<Result<TeamPerson>> add(String teamProfileId, TeamPersonInput input);
  Future<Result<TeamPerson>> update(String personId, TeamPersonInput input);
  /// Hard delete (GDPR erasure, S90 section 8).
  Future<Result<void>> delete(String personId);
}
```

`TeamPersonInput` carries the editable fields (including `int? birthYear`, computed by the form from the typed age) and `bool publicConsent` (true sets `public_consent_at = now()` and `consent_text_version`; false clears them). The limit itself is read through `RemoteConfigService` (S91) by the controller, for display only.

## Controller API

None in this spec (S97).

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] `roster_rules` rejects exactly what S93 rejects (shared test vectors list in the test file, one per constraint).
- [ ] Every service method returns `Result`; error mapping covered for the new codes and constraint names; an unrelated `23505` is still `duplicateTeamName`.
- [ ] Models round-trip JSON with the SQL enum labels.
- [ ] Only `lib/services/supabase/` imports `supabase_flutter`.

## Tests to write

- `test/domain/roster_rules_test.dart`
- `test/models/team_profile_test.dart`, `test/models/team_person_test.dart`
- `test/services/error_mapper_test.dart` (extend)
- `test/services/supabase/supabase_team_profile_service_test.dart`, `test/services/supabase/supabase_team_roster_service_test.dart`

## Open questions

None beyond S90.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] No new user-facing strings
- [ ] Relevant `CLAUDE.md` maps and `agent_docs/error-codes.md` updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
