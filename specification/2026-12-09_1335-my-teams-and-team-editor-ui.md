# S97 My teams page and team editor (description, roster, staff)

**Status:** Draft | **Release:** v0.8.1 Teams core | **ID:** S97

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

- [ ] Create is disabled at the limit and the counter shows `count of limit`; a server `teamLimitReached` (limit lowered meanwhile) shows `myTeamsLimitReached`.
- [ ] Create requires the declaration checkbox.
- [ ] Number and position fields exist only when `player` is selected; captain chip is enabled only with `player`.
- [ ] Client validation messages match `roster_rules`; a server conflict (jersey, captain) shows the same message.
- [ ] The minor checkbox disables the consent checkbox (minors are never public, S90 D5); an age below `minor_age_threshold` (read through `RemoteConfigService`) shows the person as minor and disables it too.
- [ ] No overflow at 320 dp and text scale 2; both languages; both themes.

## Tests to write

- `test/controllers/my_teams_controller_test.dart`
- `test/controllers/team_editor_controller_test.dart`
- `test/pages/teams/my_teams_page_test.dart`
- `test/pages/teams/person_form_dialog_test.dart`

## Open questions

- Polish role names (for example "Kierownik drużyny" vs. "Menedżer") and the role list: owner to confirm (S90 section 7).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
