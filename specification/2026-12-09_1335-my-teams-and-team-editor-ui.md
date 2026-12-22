# S97 My teams page and team editor (description, roster, staff)

**Status:** Done | **Release:** v0.8.1 Teams core | **ID:** S97

**Depends on:** `2026-12-09_1330-team-profile-services.md`

## TLDR

Signed-in UI for managers. A "My teams" entry in the user menu opens `/teams` (list with "2 of 3 teams" and a create button disabled at the limit). Creating a team asks for name, optional city and description and the manager declaration checkbox. The team page `/teams/:id/manage` edits the details and the roster: add a person with first and last name, then roles as multi-select chips; number and position appear only when `player` is selected; optional alias, height, gender, age, minor checkbox and the public-display consent checkbox. Validation from `roster_rules` before the write; server conflicts mapped to messages.

## Goal

A manager can create a team within the limit and maintain its description, players and staff on web and mobile.

## Non-goals

- No visibility toggle, notice or public page (S102), no photos (S103).
- No league link requests inbox (S98) or claim links (S100).

## Legacy behaviour reference

NEW.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/router/routes.dart`, `lib/router/app_router.dart` | change | `/teams` and `/teams/:id/manage`, signed-in only (S11 guard) |
| `lib/controllers/my_teams_controller.dart` | create | load teams and limit, create, delete |
| `lib/controllers/team_editor_controller.dart` | create | load profile + roster, update details, add/update/delete person, validation state |
| `lib/pages/teams/my_teams_page.dart` | create | list, limit counter, create dialog |
| `lib/pages/teams/team_editor_page.dart` | create | details form, roster and staff sections |
| `lib/pages/teams/person_form_dialog.dart` | create | the person form (roles chips, conditional player fields, consent checkbox) |
| `lib/components/user_menu.dart` | change | "My teams" item |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `lib/pages/CLAUDE.md`, `lib/controllers/CLAUDE.md`, `lib/router/CLAUDE.md`, `lib/components/CLAUDE.md` | change | maps |

## Service API

None new (S96, S91).

## Controller API

```dart
class MyTeamsController extends BaseController {
  MyTeamsController(TeamProfileService teams, RemoteConfigService config);
  List<TeamProfile> get teams; int get limit; bool get canCreate; // teams.length < limit
  Future<void> load();
  Future<Result<TeamProfile>> create({required String name, String? city, String? description});
  Future<Result<void>> delete(String id);
}

class TeamEditorController extends BaseController {
  TeamEditorController(String teamProfileId, TeamProfileService teams, TeamRosterService roster);
  TeamProfile? get team; List<TeamPerson> get players; List<TeamPerson> get staff; // staff = no player role
  Future<void> load();
  Future<Result<TeamProfile>> saveDetails({String? name, String? city, String? description});
  RosterValidation validate(TeamPersonInput input, {String? editingId});
  Future<Result<TeamPerson>> savePerson(TeamPersonInput input, {String? editingId});
  Future<Result<void>> deletePerson(String personId); // confirm dialog in the view
}
```

`create` passes the current declaration version constant (`TeamDeclaration.version`, in `lib/domain/`), also shown in S101.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `myTeamsTitle` | My teams | Moje drużyny |
| `myTeamsCounter` | {count} of {limit} teams | {count} z {limit} drużyn |
| `myTeamsLimitReached` | You have reached the team limit. | Osiągnięto limit drużyn. |
| `myTeamsEmpty` | You do not manage any team yet. | Nie zarządzasz jeszcze żadną drużyną. |
| `teamCreate` | Create team | Utwórz drużynę |
| `teamNameLabel` | Team name | Nazwa drużyny |
| `teamCityLabel` | City (optional) | Miasto (opcjonalnie) |
| `teamDescriptionLabel` | Description | Opis |
| `teamDescriptionHint` | Do not include other people's personal data. | Nie wpisuj danych osobowych innych osób. |
| `teamDeclarationCheckbox` | I represent this team and may publish its data. | Reprezentuję tę drużynę i mogę publikować jej dane. |
| `teamRosterPlayers` | Players | Zawodnicy |
| `teamRosterStaff` | Staff | Sztab |
| `teamPersonAdd` | Add person | Dodaj osobę |
| `personFirstName` | First name | Imię |
| `personLastName` | Last name | Nazwisko |
| `personAlias` | Nickname (optional) | Pseudonim (opcjonalnie) |
| `personHeight` | Height in cm (optional) | Wzrost w cm (opcjonalnie) |
| `personGender` | Gender (optional) | Płeć (opcjonalnie) |
| `personGenderFemale` / `Male` / `Other` | Female / Male / Other | Kobieta / Mężczyzna / Inna |
| `personAge` | Age (optional) | Wiek (opcjonalnie) |
| `personIsMinor` | Minor | Osoba niepełnoletnia |
| `personMinorByAge` | Counts as a minor because of the age. | Traktowana jako niepełnoletnia ze względu na wiek. |
| `personRoles` | Roles | Role |
| `personJerseyNumber` | Number | Numer |
| `personPosition` | Position | Pozycja |
| `personPublicConsent` | This person agreed to show their name or nickname, height and photo publicly. Without consent only the number and position are public. | Ta osoba zgodziła się na publiczne pokazanie imienia i nazwiska lub pseudonimu, wzrostu i zdjęcia. Bez zgody publiczne są tylko numer i pozycja. |
| `teamRole<Value>` (10 keys: player, captain, headCoach, assistantCoach, statistician, physiotherapist, doctor, teamManager, boardMember, president) | Player, Captain, Head coach, Assistant coach, Statistician, Physiotherapist, Doctor, Team manager, Board member, President | Zawodnik, Kapitan, Pierwszy trener, Asystent trenera, Statystyk, Fizjoterapeuta, Lekarz, Kierownik drużyny, Członek zarządu, Prezes |
| `position<Value>` (6 keys: setter, outsideHitter, opposite, middleBlocker, libero, defensiveSpecialist) | Setter, Outside hitter, Opposite, Middle blocker, Libero, Defensive specialist | Rozgrywający, Przyjmujący, Atakujący, Środkowy, Libero, Zawodnik defensywny |
| `rosterErrorJerseyTaken` | Number {number} is already taken. | Numer {number} jest już zajęty. |
| `rosterErrorCaptainTaken` | The team already has a captain. | Drużyna ma już kapitana. |
| `rosterErrorPlayerFields` | A player needs a number and a position. | Zawodnik musi mieć numer i pozycję. |
| `rosterErrorRolesEmpty` | Choose at least one role. | Wybierz co najmniej jedną rolę. |
| `rosterErrorFull` | The roster is full (40 people). | Skład jest pełny (40 osób). |
| `teamDeleteConfirm` | Delete this team with its roster? League entries keep their name. | Usunąć drużynę wraz ze składem? Wpisy w ligach zachowają nazwę. |
| `personDeleteConfirm` | Delete this person and all their data? | Usunąć tę osobę i wszystkie jej dane? |

## Acceptance criteria

- [x] Create is disabled at the limit and the counter shows `count of limit`; a server `teamLimitReached` (limit lowered meanwhile) shows `myTeamsLimitReached`.
- [x] Create requires the declaration checkbox.
- [x] Number and position fields exist only when `player` is selected; captain chip is enabled only with `player`.
- [x] Client validation messages match `roster_rules`; a server conflict (jersey, captain) shows the same message.
- [x] The minor checkbox disables the consent checkbox (minors are never public, S90 D5); an age below `minor_age_threshold` (read through `RemoteConfigService`) shows the person as minor and disables it too.
- [x] No overflow at 320 dp and text scale 2; both languages; both themes.

## Tests to write

- `test/controllers/my_teams_controller_test.dart`
- `test/controllers/team_editor_controller_test.dart`
- `test/pages/teams/my_teams_page_test.dart`
- `test/pages/teams/person_form_dialog_test.dart`

## Open questions

- Polish role names (for example "Kierownik drużyny" vs. "Menedżer") and the role list: owner to confirm (S90 section 7).

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant `CLAUDE.md` maps updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Implementation deviations (S97, slice 1 of 2: controllers, domain, controller tests; iteration 1):

1. **`TeamEditorController` takes a fourth argument**, `RemoteConfigService`, to read `minor_age_threshold`. The spec API has three. `minorAgeThreshold` is a getter, and `isMinorFor(input, {currentYear})` applies the domain `isMinor` rule for the form.
2. **`MyTeamsController` and the `TeamEditorController` load** read the limit or the threshold through `RemoteConfigService.getInt` with the `RemoteConfigKeys` defaults. Both controllers expose `refreshError` for a failed background refresh, as `TeamsController` does.
3. **`TeamDeclaration` lives in `lib/domain/consent_texts.dart (moved there from team_declaration.dart in S101)`** (`version = 'team-declaration-2027-01'`), as this slice required. The privacy spec (`2026-12-09_1355`) names `lib/domain/consent_texts.dart` with `TeamDeclaration.version` and `PublicConsentText.version`. That spec is not implemented yet; when it is, the constant moves there and this file goes.
4. **No `PublicConsentText.version` in this slice.** The controller does not choose the consent text version. The view passes `consentTextVersion` in `TeamPersonInput`, as the S96 Backtrack item 1 allows.
5. **Blank and null arguments.** In `saveDetails`, `null` keeps a field and a blank string clears `city` or `description`. Names, city and description are trimmed. A blank alias becomes null. `MyTeamsController.create` also trims and sends blank city or description as null.
6. **Name check before the call.** `create` and `saveDetails` check the team name with `validateTeamName` and return `Validation({'name': code})` with no call. The spec only named roster rules here.
7. **`savePerson` returns `Validation` for a broken input.** The field keys are `RosterRule` names (the rule set, not messages); the page calls `validate` for the messages. An edit calls `TeamRosterService.list` again and passes that fresh row to `update`, because the service has no `get`. A person missing from the fresh list is `NotFound`.
8. **Minors never send consent (added rule).** `savePerson` (and `validate`) drop `publicConsent` and `consentTextVersion` for a person who is a minor by the checkbox or by age (S90 D5, the spec's "minor checkbox disables the consent checkbox"). The DB does not refuse it, so this is a client-side rule only. The age check reads `DateTime.now()` inside the controller.
9. **Team lookup by `myTeams`.** `TeamProfileService` has no `get(id)`, so `TeamEditorController.load` finds the team among `myTeams()`. A team the caller does not manage is `NotFound`.
10. **Server conflicts are not mapped here.** `Err(Conflict(kind))` from the services is returned unchanged, so the page picks the l10n text for `teamRosterFull`, `duplicateJerseyNumber`, `duplicateCaptain` and `teamLimitReached`. `NotFound` from `delete` (a manager, not the owner) is returned unchanged for the page's friendly message.

Uncertainties for the next slice: the Polish role and consent wording (open question above); whether the page should also block consent for a minor when the age is only typed (the controller already drops it, so the checkbox is only a hint).

Implementation deviations (S97, slice 2 of 2: l10n, router, menu, pages, page tests):

11. **`AppDependencies` gets two optional fields**, `teamProfiles` (TeamProfileService) and `teamRoster` (TeamRosterService), so the existing test constructions keep compiling. `bootstrapApp` passes the Supabase services, the test helpers pass fakes, and the pages read them with `!`.
12. **`PublicConsentText.version`** (`public-consent-2027-01`) sat in `lib/domain/team_declaration.dart` (moved to `consent_texts.dart` in S101), next to `TeamDeclaration`. The privacy spec (`2026-12-09_1355`) names `lib/domain/consent_texts.dart`; the move happens when that spec is built.
13. **Extra l10n keys** (69 keys in total, both ARB files): the spec's table plus `teamPersonAddTitle`, `teamPersonEditTitle`, `teamDetailsTitle`, `teamDeleteAction`, `teamCreated`, `teamSaved`, `teamProfileDeleted`, `personSaved`, `personDeleted`, `myTeamsNotOwner`, `myTeamsLastOwner` (lastTeamOwner; no leave action exists in this slice, so only the mapper uses it), and the roster messages `rosterErrorNames`, `rosterErrorAlias`, `rosterErrorHeight`, `rosterErrorBirthYear`, `rosterErrorJerseyRange`, `rosterErrorCaptainNeedsPlayer`, `rosterErrorInvalid` (the fallback for rules without a text). `teamDeleteAction` is not used: team delete lives on the My teams list, as in slice 1's API, and the editor only manages people and details.
14. **Team delete on the My teams page.** The confirm dialog only asks; the page calls `MyTeamsController.delete` and shows the result, so a non-owner gets `myTeamsNotOwner` instead of the generic text.
15. **Age instead of birth date.** The form takes an age (0 to 120) and sends the birth year computed from it. The age-minor rule uses `TeamEditorController.isMinorFor`.
16. **Captain and player rules in the chips.** The captain chip is disabled without the player role. Removing the player role also removes the captain. Number and position appear with the player role.
17. **AlertDialog for both forms** (the person form and the create dialog), not the Dialog and bottom sheet of the team dialog. Both are scrollable and fit 320 dp.
18. **Person validation messages** come from the `RosterRule` set through `rosterRuleMessage`. A rule without its own text (roles distinct, consent fields) shows `rosterErrorInvalid`. Server conflicts use `teamErrorMessage`, which keeps the `ConflictKind` text distinct.
19. **Page titles.** The team pages show their title as a `PageHeading` in the body (S113), since the bar carries no title.
20. **Routes.** `/teams` and `/teams/:teamId/manage` are protected in `auth_guard.dart`; the back overlay on the editor goes to `/teams` through `AppScaffold.backPath`, not through `Routes.backPathFor`.
21. **Tests.** The person form tests use a taller test view (800x1600, the form is taller than the default 800x600); the 320 dp case uses 320x640 and text scale 2.

22. **Verifier iteration 2 (tests only, no product change).** Added: page tests for the server conflicts (teamLimitReached in the create dialog, teamRosterFull on add, duplicate jersey and duplicate captain on edit) and a unit test of `teamErrorMessage` and `rosterRuleMessage`; a dark theme pump with 320 dp and text scale 2 for My teams and the person form; a create dialog test at 320 dp and text scale 2; `team_editor_page_test.dart` at 320x640, text scale 2, Polish, with a roster; auth guard cases for `/teams` and `/teams/:id/manage`. No backtrack was skipped.

Uncertainties: the gender dropdown has an empty first item (to clear the choice); the role chips are not in a Semantics group.
