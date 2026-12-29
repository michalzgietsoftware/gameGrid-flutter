import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../components/app_error_message.dart';
import '../../components/request_card.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/notifications_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league_member.dart';
import '../../models/my_league_invitation.dart';
import '../../models/my_referee_assignment.dart';
import '../../models/team_link_request.dart';
import '../teams/link_accept_dialog.dart';
import '../teams/team_messages.dart';
import 'dashboard_section_frame.dart';

/// Notifications section of the dashboard (S141, S142), the first section: every answer that waits for the
/// user, newest first. A league request (S98) shows its sentence with Accept (asks first, as on My
/// teams) and Decline; a pending league invitation (S142) shows its sentence with Accept and Decline (no
/// dialog); a pending referee assignment (S106) shows its line with Confirm and Decline. Each item is one
/// full-width [RequestCard].
///
/// The page shows the section only while [NotificationsController.showSection]. [onAnswered] tells the
/// page an answer went through (and whether it accepted), so it refreshes what the item changes. A refused
/// answer shows its message and keeps the item.
class NotificationsSection extends StatefulWidget {
  const NotificationsSection({
    super.key,
    required this.controller,
    required this.onAnswered,
  });

  final NotificationsController controller;

  /// Called after an answer succeeded, with the item that was answered and whether it was accepted.
  final void Function(PendingItem item, {required bool accept}) onAnswered;

  @override
  State<NotificationsSection> createState() => _NotificationsSectionState();
}

class _NotificationsSectionState extends State<NotificationsSection> {
  /// Items whose accept dialog is open. A tap on Accept while it is open does nothing, so a double tap
  /// cannot open a second dialog and answer twice.
  final Set<String> _confirming = {};

  @override
  Widget build(BuildContext context) {
    // Rebuilds on its own when the items or the state change.
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _content(context),
    );
  }

  Widget _content(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DashboardSectionFrame(
      title: l10n.dashboardSectionNotifications,
      state: widget.controller.state,
      error: widget.controller.error,
      onRetry: () => widget.controller.load(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final item in widget.controller.items)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: switch (item) {
                TeamLinkItem(:final request) => _linkCard(
                  context,
                  item,
                  request,
                ),
                RefereeAssignmentItem(:final assignment) => _refereeCard(
                  context,
                  item,
                  assignment,
                ),
                LeagueInvitationItem(:final invitation) => _invitationCard(
                  context,
                  item,
                  invitation,
                ),
              },
            ),
        ],
      ),
    );
  }

  /// Accept asks first (the dialog shows the request text, and the public-league note when the league is
  /// public); Decline acts at once.
  Future<void> _acceptLink(
    BuildContext context,
    PendingItem item,
    TeamLinkRequest request,
  ) async {
    if (!_confirming.add(item.id)) return;
    final bool? confirmed;
    try {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => LinkAcceptDialog(
          text: requestSentence(AppLocalizations.of(context), request),
          showNote: request.leagueIsPublic == true,
        ),
      );
    } finally {
      _confirming.remove(item.id);
    }
    if (confirmed != true || !context.mounted) return;
    await _answer(context, item, accept: true);
  }

  Future<void> _answer(
    BuildContext context,
    PendingItem item, {
    required bool accept,
  }) async {
    final result = accept
        ? await widget.controller.accept(item)
        : await widget.controller.decline(item);
    if (!context.mounted) return;
    final snackbar = const SnackbarService();
    switch (result) {
      case Ok<void>():
        widget.onAnswered(item, accept: accept);
        // A referee answer and an accepted invitation have no success text (the sections they change show it).
        final l10n = AppLocalizations.of(context);
        switch (item) {
          case TeamLinkItem():
            snackbar.showSuccess(
              context,
              accept ? l10n.linkRequestAccepted : l10n.linkRequestDeclined,
            );
          case LeagueInvitationItem() when !accept:
            snackbar.showSuccess(context, l10n.leagueInvitationDeclined);
          case RefereeAssignmentItem() || LeagueInvitationItem():
            break;
        }
      case Err<void>(:final error):
        snackbar.showError(
          context,
          item is TeamLinkItem
              ? teamErrorMessage(context, error)
              : appErrorMessage(context, error),
        );
    }
  }

  Widget _linkCard(
    BuildContext context,
    PendingItem item,
    TeamLinkRequest request,
  ) {
    final l10n = AppLocalizations.of(context);
    final busy = widget.controller.isBusy(item.id);
    return RequestCard(
      text: Text(requestSentence(l10n, request)),
      actions: [
        FilledButton(
          onPressed: busy || _confirming.contains(item.id)
              ? null
              : () => _acceptLink(context, item, request),
          child: Text(l10n.linkRequestAccept),
        ),
        OutlinedButton(
          onPressed: busy ? null : () => _answer(context, item, accept: false),
          child: Text(l10n.linkRequestDecline),
        ),
      ],
    );
  }

  Widget _invitationCard(
    BuildContext context,
    PendingItem item,
    MyLeagueInvitation invitation,
  ) {
    final l10n = AppLocalizations.of(context);
    final busy = widget.controller.isBusy(item.id);
    return RequestCard(
      text: Text(
        l10n.notificationLeagueInvitation(
          invitation.invitedByName ?? l10n.leagueInvitationUnknownInviter,
          invitation.leagueName,
          invitation.season,
          _roleLabel(l10n, invitation.role),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: busy ? null : () => _answer(context, item, accept: true),
          child: Text(l10n.linkRequestAccept),
        ),
        OutlinedButton(
          onPressed: busy ? null : () => _answer(context, item, accept: false),
          child: Text(l10n.linkRequestDecline),
        ),
      ],
    );
  }

  Widget _refereeCard(
    BuildContext context,
    PendingItem item,
    MyRefereeAssignment assignment,
  ) {
    final l10n = AppLocalizations.of(context);
    final busy = widget.controller.isBusy(item.id);
    final when = DateFormat.yMMMEd(l10n.localeName)
        .add_Hm()
        .format(assignment.scheduledAt.toLocal());
    return RequestCard(
      text: Text(
        l10n.notificationRefereeAssignment(
          assignment.homeTeamName,
          assignment.awayTeamName,
          assignment.leagueName,
          when,
        ),
      ),
      actions: [
        FilledButton(
          onPressed: busy ? null : () => _answer(context, item, accept: true),
          child: Text(l10n.myRefereeingConfirm),
        ),
        OutlinedButton(
          onPressed: busy ? null : () => _answer(context, item, accept: false),
          child: Text(l10n.myRefereeingDecline),
        ),
      ],
    );
  }
}

String _roleLabel(AppLocalizations l10n, LeagueRole role) => switch (role) {
  LeagueRole.owner => l10n.roleOwner,
  LeagueRole.admin => l10n.roleAdmin,
  LeagueRole.viewer => l10n.roleViewer,
};
