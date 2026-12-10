# S112 Statistics access list UI

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S112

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

- [ ] The section is visible to every manager and statistician of the team; add and remove controls only for the team owner and the team's statisticians (a plain manager sees the list read-only); others never see the section (widget not in the tree).
- [ ] Managers and statisticians appear as implicit "via role" rows without a remove button; granting to one of them shows `statsAccessAlreadyHasAccess`.
- [ ] Adding by email works only for registered users; the list shows display names, never emails.
- [ ] Removing an entry updates the list; a grantee can remove their own entry from the profile.
- [ ] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/statistics_access_controller_test.dart`
- `test/pages/teams/statistics_access_section_test.dart`
- `test/services/supabase/supabase_statistics_access_service_test.dart`

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
