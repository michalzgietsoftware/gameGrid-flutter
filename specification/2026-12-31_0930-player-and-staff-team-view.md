# S178 Player and staff view: dashboard section, own card and notebook

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S178

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-31_0920-player-notes-ui.md`, `2026-12-31_0925-team-member-invitations-ui.md`, `2026-12-28_1030-role-based-dashboard.md`, `2026-12-28_1050-dashboard-notifications-section.md`

## TLDR

UI. A user linked to a team as a player or as staff gets a dashboard section "Teams I belong to" and a team page. A player sees the team, the roster projection and the own card: the notes the team shows and the own availability. A coach or statistician sees the roster and opens the notebook of S176 for each player. New notes for the player show up as one entry per team in the notifications section. No chat and no reply.

## Goal

A player sees what the coach shared, and staff work with notes without being a team manager.

## Non-goals

- No editing of the roster by staff or players. No e-mail or push (S172 T18).
- No statistics reports here (S181).

## Legacy behaviour reference

NEW. Patterns: dashboard sections (S139), notifications section (S141).

## Design notes

- Dashboard: a section shown when `myStaffLinks` returns at least one team with the access level `staff` or `player`. Each card: team name and logo, access level, a badge with the number of unseen notes.
- Route `/teams/:teamId/member`. The page reads `team_access_level` through the link row and loads `get_team_roster_for_member`.
- Player: tabs "My card" and "Team". "My card" calls `my_player_card`, shows the notes by category with their date and no author, and the own availability (read only). Opening it calls `mark_my_notes_seen`.
- Staff: the roster list; a tap on a player opens the notebook page of S176 (the same route). Staff do not see the team defaults section or the export.
- Notifications: `my_unseen_notes` adds one item per team, "New notes from {team}", that opens the card. The item disappears when the notes are seen.
- Plan ended: the page shows the `teamPlanEnded` banner of S176 instead of the card or the notebook.
- A manager who opens the route is sent to the team editor.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `lib/services/team_notes_service.dart` (+ implementation, fake) | change | `myPlayerCard`, `myUnseenNotes`, `markNotesSeen` |
| `lib/services/team_roster_service.dart` (+ implementation, fake) | change | `rosterForMember` |
| `lib/models/player_card.dart`, `lib/models/roster_member.dart` | create | models |
| `lib/controllers/member_team_controller.dart` | create | page logic |
| `lib/controllers/dashboard_sections_controller.dart`, `lib/controllers/notifications_controller.dart` | change | new section, unseen notes |
| `lib/pages/teams/member_team_page.dart`, `lib/pages/teams/player_card_view.dart`, `lib/pages/dashboard/member_teams_section.dart` | create | views |
| `lib/pages/dashboard/dashboard_page.dart`, `lib/pages/dashboard/notifications_section.dart` | change | section, item |
| `lib/router/routes.dart`, `lib/router/app_router.dart` | change | route and guard |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
Future<Result<PlayerCard>> myPlayerCard(String teamProfileId);
Future<Result<Map<String, int>>> myUnseenNotes(); // team profile id -> count
Future<Result<void>> markNotesSeen(String teamProfileId);
Future<Result<List<RosterMember>>> rosterForMember(String teamProfileId);
```

## Controller API

```dart
class MemberTeamController extends ChangeNotifier {
  MemberTeamController(String teamProfileId, TeamRosterService roster, TeamNotesService notes, TeamPlanService plan);
  Future<void> load();
  TeamAccessLevel? get accessLevel;
  PlayerCard? get card;
  List<RosterMember> get roster;
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `dashboardMemberTeams` | Teams I belong to | Drużyny, do których należę |
| `memberTeamMyCard` | My card | Moja karta |
| `memberTeamRoster` | Team | Drużyna |
| `memberCardEmpty` | The team has not shared any notes with you yet. | Drużyna nie udostępniła Ci jeszcze żadnych notatek. |
| `memberAccessPlayer` | Player | Zawodnik |
| `memberAccessStaff` | Staff | Sztab |
| `notificationNewNotes` | New notes from {team} | Nowe notatki od drużyny {team} |
| `memberUnseenBadge` | {count} new | Nowe: {count} |

## Acceptance criteria

- [ ] The dashboard section appears only for a user linked as staff or player.
- [ ] A player sees only what `my_player_card` returns; no author name is shown; the roster tab shows only the projection fields.
- [ ] Staff open a player's notebook and can write; the defaults section and the export are not shown to them.
- [ ] The notification item appears with unseen notes and is gone after the card was opened.
- [ ] With `plan_required` the page shows the banner.
- [ ] S172 measures: M1 is inherited from the note dialog of S176 (staff write through it).
- [ ] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/member_team_controller_test.dart`
- `test/controllers/dashboard_sections_controller_test.dart` (extended)
- `test/controllers/notifications_controller_test.dart` (extended)
- `test/pages/teams/member_team_page_test.dart`
- `test/pages/dashboard/member_teams_section_test.dart`

## Open questions

1. S182 (policies) must be merged before this spec reaches production. It is not a code dependency.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
