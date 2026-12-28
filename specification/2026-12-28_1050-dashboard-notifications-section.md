# S141 Dashboard notifications section and full-width request cards

**Status:** Draft | **Release:** v0.9.1 Team editor polish and account roles | **ID:** S141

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

- [ ] With one pending league request and one pending referee assignment, the section shows both, newest first, above My teams (controller and widget test).
- [ ] Accept and Decline call the right service and the item leaves the list; a refusal keeps it and shows the message (controller test).
- [ ] With nothing pending the section is not shown (widget test).
- [ ] The request card is as wide as the team card on the dashboard and on "My teams" at 1200 dp and at 360 dp (widget test comparing the rendered widths).
- [ ] Both ARB files carry the keys.

## Tests to write

- `test/controllers/notifications_controller_test.dart`
- `test/pages/dashboard/notifications_section_test.dart`
- `test/components/request_card_test.dart`
- `test/pages/teams/link_requests_section_test.dart` (extended: full width)

## Open questions

1. Should answered or expired items stay visible for a while ("Accepted")? Default: no, the item leaves at once and a snackbar confirms.

## Done when

The standard checklist; on the test site a team manager with a pending league request sees it on the dashboard in a full-width card and accepts it there.
