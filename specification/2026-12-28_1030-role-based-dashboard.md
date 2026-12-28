# S139 Role-based dashboard

**Status:** Draft | **Release:** v0.9.2 Account roles and role-based dashboard | **ID:** S139

**Depends on:** `2026-12-28_1020-account-roles-in-the-app.md`, `2026-12-06_1030-dashboard-league-list-by-status.md`, `2026-12-06_1415a-referee-assignment-notifications.md`, `2026-12-09_1335-my-teams-and-team-editor-ui.md`

## TLDR

`/dashboard` stops being only a league list. It becomes a page of sections, each shown when the user's account role or their data unlocks it: My teams, My leagues, My refereeing, Statistics. A team manager without leagues sees only their teams; an invited league admin without `organizer` still sees the league. A user with no role and no data sees a short "no roles yet" state. The existing league list, "My teams" and "My refereeing" pages stay; the dashboard shows a compact summary of each with a link to the full page.

## Goal

Each user lands on what they actually work with.

## Non-goals

- No change of the full pages `/teams`, `/referee-assignments`, the league page or the statistics pages.
- No reordering by the user, no hiding of sections by choice.
- No new data: the sections reuse the existing services.

## Legacy behaviour reference

Changes SCR-DASHBOARD (S19). NEW scope: decision 0023.

## Behaviour

| Section | Shown when | Content | Actions |
|---|---|---|---|
| My teams | `team_owner`, or the user manages at least one team | the user's teams (name, league count), at most 6, then "All my teams" | "Create team" with `team_owner` (S138 rules) |
| My leagues | `organizer`, or the user is a member of at least one league | the S19 grouped list (Planned / Active / Finished), unchanged | "Create league" with `organizer` |
| My refereeing | `referee` | pending and next confirmed assignments, at most 5, then "All assignments" | respond to a pending one (S106 actions) |
| Statistics | `statistician` | the teams the user keeps statistics for, with a link to each statistics page | none |

- **Order:** My teams, My leagues, My refereeing, Statistics. A section with no content and no create action is left out.
- **No section shown:** the page shows `dashboardNoRolesTitle` and `dashboardNoRolesBody`.
- **Loading and errors:** each section loads on its own and shows its own error with retry; one failing section does not hide the others. The page waits for `AccountRolesController.loaded` before deciding which sections to show.
- **Menu:** "My teams" and "My refereeing" stay in the user menu (S138 rules) as shortcuts.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/controllers/dashboard_sections_controller.dart` | create | which sections show, from the roles and the per-section data |
| `lib/pages/dashboard/dashboard_page.dart` | change | sections layout; the league list becomes one section |
| `lib/pages/dashboard/teams_section.dart` | create | My teams summary |
| `lib/pages/dashboard/refereeing_section.dart` | create | My refereeing summary |
| `lib/pages/dashboard/statistics_section.dart` | create | Statistics summary |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `lib/pages/CLAUDE.md`, `lib/controllers/CLAUDE.md` | change | file maps |
| tests listed below | create / change | |

## Service API

None new: `TeamProfileService` (my teams), `LeagueService` (my leagues), `MatchRefereeService.myAssignments`, `TeamRosterService.myStaffLinks`.

## Controller API

```dart
enum DashboardSection { teams, leagues, refereeing, statistics }

class DashboardSectionsController extends ChangeNotifier with LoadableController {
  DashboardSectionsController(AccountRolesController roles, TeamProfileService teams, LeagueService leagues,
      MatchRefereeService referees, TeamRosterService roster);
  List<DashboardSection> get visible;   // in the fixed order
  bool get noRoles;                     // nothing visible after everything loaded
  Future<void> load();
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `dashboardSectionTeams` | My teams | Moje drużyny |
| `dashboardSectionLeagues` | My leagues | Moje ligi |
| `dashboardSectionRefereeing` | My refereeing | Moje sędziowanie |
| `dashboardSectionStatistics` | Statistics | Statystyki |
| `dashboardAllTeams` | All my teams | Wszystkie moje drużyny |
| `dashboardAllAssignments` | All assignments | Wszystkie przydziały |
| `dashboardNoRolesTitle` | No roles yet | Nie masz jeszcze ról |
| `dashboardNoRolesBody` | Your account has no role yet. Ask the administrator, or open an invitation link you received. | Twoje konto nie ma jeszcze żadnej roli. Poproś administratora albo otwórz otrzymany link z zaproszeniem. |

## Acceptance criteria

- [ ] A user with `team_owner` and no league sees only My teams (controller and widget test).
- [ ] A league admin without `organizer` sees My leagues with the league and no "Create league" (widget test).
- [ ] A user with no role and no data sees the no-roles state (widget test).
- [ ] A referee sees My refereeing with the pending assignment and can accept it from the dashboard (widget test with the fake service).
- [ ] A statistician sees Statistics with their teams (widget test).
- [ ] One section failing shows its error and retry while the others render (controller test).
- [ ] Layout works at 360 dp width without horizontal scroll (widget test at phone size).

## Tests to write

- `test/controllers/dashboard_sections_controller_test.dart`
- `test/pages/dashboard/dashboard_page_test.dart` (changed)
- `test/pages/dashboard/teams_section_test.dart`
- `test/pages/dashboard/refereeing_section_test.dart`
- `test/pages/dashboard/statistics_section_test.dart`

## Open questions

1. Section order. Default: My teams first (the owner's scenario), then My leagues, My refereeing, Statistics.
2. The landing redirect after sign-in stays `/dashboard`. Default: yes.

## Done when

The standard checklist; on the test site a team-owner-only account lands on a dashboard with only its teams.
