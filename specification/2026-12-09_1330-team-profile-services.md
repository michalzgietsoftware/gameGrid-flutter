# S96 Flutter models and services for team profiles and roster

**Status:** Done | **Release:** v0.8.1 Teams core | **ID:** S96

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

- [x] `roster_rules` rejects exactly what S93 rejects (shared test vectors list in the test file, one per constraint).
- [x] Every service method returns `Result`; error mapping covered for the new codes and constraint names; an unrelated `23505` is still `duplicateTeamName`.
- [x] Models round-trip JSON with the SQL enum labels.
- [x] Only `lib/services/supabase/` imports `supabase_flutter`.

## Tests to write

- `test/domain/roster_rules_test.dart`
- `test/models/team_profile_test.dart`, `test/models/team_person_test.dart`
- `test/services/error_mapper_test.dart` (extend)
- `test/services/supabase/supabase_team_profile_service_test.dart`, `test/services/supabase/supabase_team_roster_service_test.dart`

## Open questions

None beyond S90.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] No new user-facing strings
- [x] Relevant `CLAUDE.md` maps and `agent_docs/error-codes.md` updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Implementation deviations from the sections above (S96, iteration 1):

1. **`TeamPersonInput.consentTextVersion`** (`String?`) was added. Without it the service cannot send `consent_text_version` with `publicConsent`. The database requires both consent fields together (S93), so the form passes the version it showed.
2. **`TeamProfileService.update` clear flags.** `clearCity` and `clearDescription` (default false) were added, like `clearLogo` in `TeamService` (S27). A null argument cannot clear a field, and a user must be able to remove a city or description.
3. **`TeamProfile.myRole` is `TeamManagerRole?`** with a new enum `TeamManagerRole { owner, manager }` in `lib/models/team_profile.dart`. The spec did not name the type. It is null when the profile was read without the `team_managers` embed. The JSON key is `my_role`, which is not a column.
4. **`TeamPerson` has more fields than listed**: `publicConsentBy` (read only; the database writes it), `createdAt` and `updatedAt`. The last two are nullable so the form can build a draft before the first save. `validatePerson` takes a `TeamPerson`, so the form builds a draft with an empty `id`.
5. **`validatePerson` returns `RosterValidation` with a `Set<RosterRule>`**, not field messages. The rule set is wider than the list in the spec: name and alias length, birth year 1900 to 2100 and consent fields are checked too, so that the function rejects everything S93 rejects that a Dart value can express. Not covered: a NULL role element and enum labels, which the Dart types cannot hold.
6. **`ConflictKind` text.** The five new kinds share the generic `errorConflict` text in `lib/components/app_error_message.dart`. No l10n key was added, as the spec requires.
7. **Error mapping beyond the spec's list.** `P0002` maps to `NotFound` in the generic mapper (the spec asked for it on the link codes; the doc row for `P0002` lists the same). `not_authenticated` maps to `Unauthenticated` in the generic mapper, not only in the RPC wrappers. The team services treat a 22P02 as NotFound only when its message names `uuid` (`isInvalidUuid`), because an enum error has the same code. `23514` and enum `22P02` stay `Unknown`, as the spec allowed when not trivial.
8. **Injected seams.** `SupabaseTeamProfileService` takes `currentUserId` as `SupabaseProfileService` does, so tests run without a session. `SupabaseTeamRosterService` takes an optional clock `now`, so the consent time is testable.
9. **No `lib/models/CLAUDE.md` exists.** The spec's "lib/models/ notes" line has nothing to update. The model files are listed in the root `CLAUDE.md` project structure only as a folder, so no map change was made.
10. **`leave` and `delete` of a team** return `NotFound` when RLS hides the row, which includes a manager who tries to delete a team they do not own. The spec only says "owner only". A separate check for `Forbidden` would need a second request, so it was not added.

Iteration 2 (verifier review):

11. **`TeamRosterService.update` signature.** It is `update(TeamPerson current, TeamPersonInput input)`, not `update(String personId, TeamPersonInput input)`. The service must know the stored consent to send consent only when it changes: an edit with unchanged consent sends neither `public_consent_at` nor `consent_text_version`, because the trigger would re-stamp the time and the attester on every save. A grant or a changed text version sends the time and the version, withdrawal sends both null. The id is `current.id`. The fake follows the same rule.
12. **Name and alias length follow the database.** `roster_rules.dart` trims only U+0020 (as `btrim` does, not Dart's `trim()`) and counts code points (`runes`), not UTF-16 units. Boundary vectors cover a tab-only name (passes), spaces only (fails), and 60, 61, 80, 81, 40 and 41 emoji.
