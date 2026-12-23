# S112 Statistics access list UI

**Status:** Done | **Release:** v0.9.0 Referee integration | **ID:** S112

**Depends on:** `2026-12-09_1420-match-statistics-and-volleyref-access.md`, `2026-12-09_1415-statistician-link-ui.md`

## TLDR

Owner decision 2026-12-09: a match's statistics are readable by the team's statisticians and all its managers (implicit, owner decision 2026-12-09), and by other registered users authorised by the team's statistician or the team owner. This spec adds the GameGrid screen for that list: in the team editor, a "Statistics access" section (visible to the team owner and the team's statisticians) shows the people with implicit access (statisticians and managers, read-only rows marked "via role") and the granted users, for all matches or one match, and lets them add a registered user by email or remove an entry. A grantee sees the teams they can read in the profile and can remove themselves. No statistics are displayed in GameGrid (decided: store only).

## Goal

Statisticians and team owners control who reads their statistics, without operator help.

## Non-goals

- No statistics display. No invitation of people without an account (the email must belong to a registered, confirmed user).

## Legacy behaviour reference

NEW.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/statistics_grant.dart` | create | `StatisticsGrant(id, userDisplayName, matchId?, matchLabel?, grantedAt)` |
| `lib/services/statistics_access_service.dart` (+ Supabase implementation, fake) | create | `list`, `grant`, `revoke`, `myGrants` (S110 RPCs) |
| `lib/controllers/statistics_access_controller.dart` | create | state, add, remove |
| `lib/pages/teams/statistics_access_section.dart` | create | list, add dialog (email, scope: all matches or one upcoming/finished match of a linked league) |
| `lib/pages/teams/team_editor_page.dart`, `lib/pages/profile/` (profile page) | change | section for owner/statisticians; "Statistics I can read" list with "Remove" |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
abstract class StatisticsAccessService {
  Future<Result<List<StatisticsGrant>>> list(String teamProfileId); // grants; implicit readers via listImplicit
  Future<Result<List<ImplicitStatisticsReader>>> listImplicit(String teamProfileId); // managers and statisticians
  Future<Result<StatisticsGrant>> grant(String teamProfileId, {required String email, String? matchId});
  Future<Result<void>> revoke(String grantId);
  Future<Result<List<MyStatisticsGrant>>> myGrants();
}
```

`user_not_found` maps to `Validation`/`NotFound` with `statsAccessUserNotFound`; `not_authorised_for_statistics` to `Forbidden`.

## Controller API

```dart
class StatisticsAccessController extends BaseController {
  StatisticsAccessController(String teamProfileId, StatisticsAccessService access);
  List<StatisticsGrant> get grants; List<ImplicitStatisticsReader> get implicitReaders; bool get canManage; // owner or statistician
  Future<void> load();
  Future<Result<void>> add({required String email, String? matchId});
  Future<Result<void>> remove(String grantId);
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `statsAccessTitle` | Statistics access | Dostęp do statystyk |
| `statsAccessExplain` | The team's managers and statisticians can always open this team's match statistics. Other people need to be added here. | Menedżerowie i statystycy drużyny zawsze mogą otwierać statystyki jej meczów. Inne osoby trzeba dodać tutaj. |
| `statsAccessViaRole` | via role | z racji roli |
| `statsAccessAlreadyHasAccess` | This person already has access through their role. | Ta osoba ma już dostęp z racji swojej roli. |
| `statsAccessAdd` | Add person | Dodaj osobę |
| `statsAccessEmail` | Email of a registered user | E-mail zarejestrowanego użytkownika |
| `statsAccessScopeAll` | All matches | Wszystkie mecze |
| `statsAccessScopeMatch` | One match | Jeden mecz |
| `statsAccessUserNotFound` | No registered user with this email. | Brak zarejestrowanego użytkownika z tym adresem e-mail. |
| `statsAccessRemove` | Remove | Usuń |
| `profileStatsICanRead` | Statistics I can read | Statystyki, które mogę czytać |

## Acceptance criteria

- [x] The section is visible to every manager and statistician of the team; add and remove controls only for the team owner and the team's statisticians (a plain manager sees the list read-only); others never see the section (widget not in the tree).
- [x] Managers and statisticians appear as implicit "via role" rows without a remove button; granting to one of them shows `statsAccessAlreadyHasAccess`.
- [x] Adding by email works only for registered users; the list shows display names, never emails.
- [x] Removing an entry updates the list; a grantee can remove their own entry from the profile.
- [x] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/statistics_access_controller_test.dart`
- `test/pages/teams/statistics_access_section_test.dart`
- `test/services/supabase/supabase_statistics_access_service_test.dart`

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant `CLAUDE.md` maps updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Implementation (S112 iteration 1) deviates from the spec as follows. Each item is a decision taken while building the slice.

1. **Base class.** `BaseController` does not exist. The controllers are `ChangeNotifier` with the `LoadableController` mixin (`lib/controllers/base_controller.dart`), as the earlier controllers.
2. **Extra migration `20261222200000_my_statistics_grants.sql`** with two RPCs, both with pgTAP (`supabase/tests/my_statistics_grants.test.sql`):
   - `my_statistics_grants()`: the caller's own grants with the team profile name and the match label (`home - away`), no e-mails. The spec allowed it.
   - `list_team_statistics_matches(p_team_profile_id)`: the matches of the league entries linked to the profile, every status, for managers and statisticians of the team. Added because no existing service lists these matches for a team manager who is not a league member (league RLS hides them). Needed for the one-match scope and the match labels.
3. **Service API.** `myGrants()` and `listMatches(teamProfileId)` are the names used. `list` returns the grants without a match label; `listImplicit` returns the via-role rows (the RPC `list_statistics_access` is called once per method). Models: `StatisticsGrant` has `id, userDisplayName, matchId, matchLabel, grantedAt` (no `userId`); extra classes `ImplicitStatisticsReader`, `MyStatisticsGrant` and `StatisticsMatch` in `lib/models/statistics_grant.dart`.
4. **Match labels.** The controller fills `StatisticsGrant.matchLabel` from the team's match list (`withMatchLabel`), because the list RPC returns only the match id.
5. **Controller constructor.** `StatisticsAccessController(teamProfileId, service, {currentUserId})`. The named `currentUserId` is extra. `canManage` is computed from the implicit rows: the caller's own row has via role `owner` or `statistician`. This needs no second call and no team-role lookup in the page. The server still checks every write.
6. **Controller add and remove.** `add({email, matchId})` and `remove(grantId)` return `Result<void>`, as in the spec's intent. The implicit readers are shown once per user (a user with two roles appears once).
7. **Conflict kinds instead of Validation or NotFound.** `user_not_found` maps to `Conflict(ConflictKind.statsUserNotFound)` and `already_has_access` to `Conflict(ConflictKind.statsAlreadyHasAccess)`, so the spec's texts (`statsAccessUserNotFound`, `statsAccessAlreadyHasAccess`) show through `appErrorMessage`. Two new `ConflictKind` values.
8. **Extra l10n keys** (both ARB files): `statsAccessNone` (no grant in the team section), `statsAccessNoMatches` (one-match scope, no match yet), `profileStatsICanReadEmpty` (profile empty state). The spec lists no empty texts.
9. **Profile controller.** `MyStatisticsGrantsController` (`lib/controllers/my_statistics_grants_controller.dart`) and `StatisticsGrantsSection` (`lib/pages/profile/statistics_grants_section.dart`) are new files for the profile list. Remove in the profile is direct (no confirm dialog), a failure shows a snackbar.
10. **Dependencies.** `AppDependencies.statisticsAccess` is an optional field (`StatisticsAccessService?`), wired in `app_bootstrap.dart`. Without it, neither the team section nor the profile section is built (the existing tests keep compiling). The test helper `fakeDependencies` gets a `statisticsAccess` parameter.
11. **Statisticians who are not managers (iteration 2).** The team editor is for managers only (`myTeams`), so the section in the editor alone did not reach a statistician-only user. Added: a route `/teams/:teamId/statistics` (`Routes.teamStatistics`, `Routes.teamStatisticsPath(id)`, protected by the existing `/teams/` rule of `auth_guard.dart`; guard rows in `test/router/auth_guard_test.dart`), the page `StatisticsAccessPage(teamProfileId)` (`lib/pages/teams/statistics_access_page.dart`, AppScaffold back to the profile) that renders `StatisticsAccessSection`, and a "Statistics access" button on each active card of the profile's statistician roles (`StatisticianRolesSection`, only when `isActive`). The team editor keeps the section for managers. The section shows add and remove only to the owner and statisticians (`canManage`).
12. **Files.** Extra test files: `test/controllers/my_statistics_grants_controller_test.dart`, `test/fakes/fake_statistics_access_service.dart` (a fake implementing the interface, through `CallRecorder`). The spec's three test files and the profile section test are present under the spec's paths. The dialog lives in its own file `lib/pages/teams/statistics_access_dialog.dart` to keep the section under the size gate.
13. **ARB writing.** The ARB files are edited by appending the keys (the existing formatting is kept). A JSON re-dump reformatted both files, so it was reverted.
