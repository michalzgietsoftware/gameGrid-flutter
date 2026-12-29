# S141 Dashboard notifications section and full-width request cards

**Status:** Done | **Release:** v0.9.1 Team editor polish and account roles | **ID:** S141

**Depends on:** `2026-12-28_1030-role-based-dashboard.md`, `2026-12-09_1340-league-team-search-and-link-requests-ui.md`, `2026-12-06_1415a-referee-assignment-notifications.md`

## TLDR

The dashboard of S139 gets a Notifications section at the top: everything that waits for the user's answer, in one place. It lists the league requests for the user's teams (S98, accept or decline) and the pending referee assignments (S106, accept or decline); S142 adds league invitations. Each item is a full-width card with the text and the actions, the same width as the team cards. The "League requests" cards on "My teams" also become full width (today they shrink to their text).

## Goal

The user sees and answers every pending request from the dashboard, and request cards line up with the other cards.

## Non-goals

- No notification store, read or unread state, push or badge counter: the section shows what is pending now, from the existing data.
- No new kinds of notice beyond the ones listed (S142 adds league invitations).
- The full pages ("My teams", "My refereeing") keep their own lists.

## Legacy behaviour reference

NEW (owner request 2026-12-28).

## Behaviour

- **Position:** first section of the dashboard, above My teams. Shown only when at least one item is pending; hidden otherwise (no empty state).
- **Items**, newest first:
  - league request for a managed team: the S98 sentence ("{league} ({season}) wants to add {team}. Confirm only if your team really takes part in this league."), Accept and Decline;
  - pending referee assignment: league, teams, date and time, Accept and Decline (S106 actions).
- **Card:** full width of the content column (the same width as the team card), text first, the actions in a row below that wraps on a narrow screen. Answering refreshes the section and the section the item belongs to (My teams, My refereeing).
- **Errors:** a failed load shows the error with retry inside the section; a refused answer shows the existing message (`teamErrorMessage`, the S106 messages) and keeps the item.
- **"My teams" page:** the League requests cards use the same card widget, so they are full width there too.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/components/request_card.dart` | create | full-width card: text and a wrapping row of actions |
| `lib/controllers/notifications_controller.dart` | create | merges the pending items of the sources, sorted, with per-item busy state |
| `lib/pages/dashboard/notifications_section.dart` | create | the section |
| `lib/pages/dashboard/dashboard_page.dart`, `lib/controllers/dashboard_sections_controller.dart` | change | the section first; `DashboardSection.notifications` |
| `lib/pages/teams/link_requests_section.dart` | change | uses `RequestCard` (stretch to full width) |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |
| `lib/components/CLAUDE.md`, `lib/pages/CLAUDE.md`, `lib/controllers/CLAUDE.md` | change | file maps |

## Service API

None new: `TeamLinkService.incomingRequests` (S98), `MatchRefereeService.myAssignments` and `respond` (S106).

## Controller API

```dart
sealed class PendingItem { DateTime get createdAt; String get id; }
final class TeamLinkItem extends PendingItem { final TeamLinkRequest request; }
final class RefereeAssignmentItem extends PendingItem { final MyRefereeAssignment assignment; }

class NotificationsController extends ChangeNotifier with LoadableController {
  NotificationsController(TeamLinkService links, MatchRefereeService referees, AccountRolesController roles);
  List<PendingItem> get items;          // newest first
  bool isBusy(String id);
  Future<void> load();
  Future<Result<void>> accept(PendingItem item);
  Future<Result<void>> decline(PendingItem item);
}
```

Sources the user cannot have are not called (no referee role: no assignment read).

## l10n keys

| Key | EN | PL |
|---|---|---|
| `dashboardSectionNotifications` | Notifications | Powiadomienia |
| `notificationRefereeAssignment` | You are asked to referee {home} vs {away} ({league}) on {date}. | Prośba o sędziowanie meczu {home} - {away} ({league}) w dniu {date}. |

The league request sentence reuses the S98 key.

## Acceptance criteria

- [x] With one pending league request and one pending referee assignment, the section shows both, newest first, above My teams (controller and widget test).
- [x] Accept and Decline call the right service and the item leaves the list; a refusal keeps it and shows the message (controller test).
- [x] With nothing pending the section is not shown (widget test).
- [x] The request card is as wide as the team card on the dashboard and on "My teams" at 1200 dp and at 360 dp (widget test comparing the rendered widths).
- [x] Both ARB files carry the keys.

## Tests to write

- `test/controllers/notifications_controller_test.dart`
- `test/pages/dashboard/notifications_section_test.dart`
- `test/components/request_card_test.dart`
- `test/pages/teams/link_requests_section_test.dart` (extended: full width)

## Open questions

1. Should answered or expired items stay visible for a while ("Accepted")? Default: no, the item leaves at once and a snackbar confirms.

## Done when

The standard checklist; on the test site a team manager with a pending league request sees it on the dashboard in a full-width card and accepts it there.

## Backtrack

- Extra file `lib/pages/teams/link_accept_dialog.dart` (`LinkAcceptDialog`): the S98 accept dialog moved out of `link_requests_section.dart` so the dashboard section asks first too (same dialog, same note). Not in the table.
- `requestSentence` (the S98 request text) moved from `link_requests_section.dart` to `lib/pages/teams/team_messages.dart`, where both the My teams section and the dashboard section read it. No text change.
- Sort key of a referee assignment: `my_referee_assignments()` returns no creation time, so `RefereeAssignmentItem.createdAt` is the match time (`scheduledAt`). Requests keep their `created_at`. "Newest first" therefore holds for requests, and for assignments it orders by match time. Adding a creation time to the RPC would change the referee contract (`docs/referee-app-contract.md`), so it was not done here.
- `PendingItem.createdAt` of a request without a creation time sorts last (the service always selects `created_at`; this is a guard only).
- Accept of a league request in the section asks first (`LinkAcceptDialog`), as the S98 inbox does. The spec does not say; this keeps one rule for both places. Decline acts at once.
- A referee answer shows no success snackbar: the spec adds no key for it, and the S106 answers show none. A league answer shows `linkRequestAccepted` / `linkRequestDeclined`.
- The notifications read waits for the account roles to load (the page calls `load()` once `AccountRolesController.loaded`), so the referee read is skipped correctly for users without the role. Each page visit loads once; pull to refresh calls the new `NotificationsController.refresh()` (silent), which the spec does not list.
- `DashboardSectionsController` gets `refreshSection(section)` (silent re-read of one section, used after an answer in Notifications) and `dataSections` (the four sections it reads). `DashboardSection.notifications` is in the enum but is never read, shown or counted there: its `_isVisible` is false and `_fetch` returns null. The page adds the section in front when `NotificationsController.showSection` is true.
- The league requests are read whenever the user is signed in, with no role gate: a team manager is a relation to a team profile, not an account role, so `team_owner` does not decide it. The database returns only the requests of the teams the user manages (an empty list otherwise).
- An assignment that is pending shows in both Notifications and My refereeing (as the spec's design implies). `dashboard_page_roles_test.dart` taps the first Confirm, which is the notification's, and one answer clears both.
- `RequestCard` takes `text: Widget` and `actions: List<Widget>` (the spec gives no signature). The width test compares the card with the dashboard team tile (`ListTile`, the dashboard's team rows) and with a team `Card` on a list shaped like My teams.
- `NotificationsController` is built only when `AppDependencies.teamLinks` and `matchReferees` are wired (both are optional there). Without them the page builds no notifications and no section, as `LinkRequestsSection` builds nothing without `teamLinks`; the dashboard tests that build partial dependencies keep working.
- Iteration 2 (review fixes): `NotificationsController.showSection` also stays true after a failed read until the next successful read, so Retry stays on screen while the retry runs. `NotificationsSection` is a `StatefulWidget` that keeps the ids of items whose accept dialog is open; a second tap on Accept while it is open does nothing.
