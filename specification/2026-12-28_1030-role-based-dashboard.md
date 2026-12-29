# S139 Role-based dashboard

**Status:** Done | **Release:** v0.9.1 Team editor polish and account roles | **ID:** S139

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

- [x] A user with `team_owner` and no league sees only My teams (controller and widget test).
- [x] A league admin without `organizer` sees My leagues with the league and no "Create league" (widget test).
- [x] A user with no role and no data sees the no-roles state (widget test).
- [x] A referee sees My refereeing with the pending assignment and can accept it from the dashboard (widget test with the fake service).
- [x] A statistician sees Statistics with their teams (widget test).
- [x] One section failing shows its error and retry while the others render (controller test).
- [x] Layout works at 360 dp width without horizontal scroll (widget test at phone size).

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

## Backtrack

- Extra file `lib/pages/dashboard/leagues_section.dart`: the league list (groups, grid, empty state, create action) moved out of `dashboard_page.dart`, which was 434 lines before this change and has to stay under 400. The spec's "the league list becomes one section" is this file.
- Extra file `lib/pages/dashboard/dashboard_section_frame.dart`: the shared heading, skeleton, error with Retry and action slot of every section. Not in the table, used by all four sections.
- The league data is read twice per visit: `DashboardSectionsController` calls `LeagueService.listMine` only for the My leagues visibility (the count), and the list itself still comes from the S19 `DashboardController`. Reason: the S19 list, its actions and its refresh stay as they were; sharing one read would have changed that controller.
- My teams summary shows the team name and city. The league count is not available from `TeamProfileService` and no new data is added.
- Create team (team owner) opens `/teams`, where the S97 create dialog lives. A dashboard dialog would need a second `MyTeamsController` on the page.
- Create league moved from the app bar header into the My leagues section header (its Actions column). The `create-league-button` test id is unchanged.
- A section with a read error stays visible with its error and Retry, so a failing read is not hidden.
- Visibility rule (owner decision, 2026-12-28, after the first review): a held role unlocks its section. My refereeing shows with `referee` and Statistics with `statistician` even with no content, each with an empty state (new keys `dashboardRefereeingEmpty`, `dashboardStatisticsEmpty`). The "left out" rule of the Behaviour section applies only to sections unlocked by data (My teams, My leagues). Data without the role does not unlock My refereeing or Statistics, as the Behaviour table says. The no-roles state shows only when the user holds no role and no section has content.
- Controller API: besides `visible`, `noRoles` and `load`, the controller has `retry(section)`, `refresh()`, `stateOf` / `errorOf`, `respond(matchId, accept)` with `isBusy`, and the preview getters. Accepting an assignment from the dashboard needs `respond`, and per-section state needs the rest.
- The page waits for `AccountRolesController.loaded`. When the first roles read fails, `AccountRolesController.error` is set and the page shows the existing `ErrorView` (error text and Retry, which calls `accountRoles.refresh()`) instead of a skeleton that never ends. The error clears on the next successful read or on sign-out (owner approved, 2026-12-28).
- The Create team action sits under the team list, not in the heading row: with the team owner and organizer roles together, the accessibility text-contrast check flagged the heading row. The root cause was not isolated.
- Test wiring: `fakeDependencies` (test helper) defaults `matchReferees` to a fake, and the ten tests that build `AppDependencies` directly pass the team profile, roster and referee fakes, as `bootstrapApp` does.
- Test file split: the S138 create-action group and the S139 role sections group moved from `test/pages/dashboard/dashboard_page_test.dart` (613 lines, over the 500 soft limit) into `test/pages/dashboard/dashboard_page_roles_test.dart`, with the roles read tests added there (owner approved, 2026-12-28).
