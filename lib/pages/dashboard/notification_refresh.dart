import '../../controllers/dashboard_controller.dart';
import '../../controllers/dashboard_sections_controller.dart';
import '../../controllers/notifications_controller.dart';

/// Refreshes what an answered notification changes on the dashboard (S141, S142): the section the item
/// belongs to. An accepted league invitation adds a league, so the My leagues section and the league list
/// are read again; a declined one changes no league and refreshes nothing else.
void refreshAfterNotificationAnswer(
  PendingItem item, {
  required bool accept,
  required DashboardSectionsController sections,
  required DashboardController leagues,
}) {
  switch (item) {
    case TeamLinkItem():
      sections.refreshSection(DashboardSection.teams);
    case RefereeAssignmentItem():
      sections.refreshSection(DashboardSection.refereeing);
    case LeagueInvitationItem() when accept:
      sections.refreshSection(DashboardSection.leagues);
      leagues.refresh();
    case LeagueInvitationItem():
      break;
  }
}
