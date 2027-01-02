import 'package:flutter/material.dart';

import '../../components/request_card.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team_link_request.dart';
import 'team_messages.dart';

/// One league request for a team the user manages (S98): its sentence with Accept and Decline, as a
/// [RequestCard]. Shared by the manager inbox on `/teams` and the dashboard Notifications section (S171).
/// A null callback disables its button (an answer is in flight, or the accept dialog is open).
class LinkRequestCard extends StatelessWidget {
  const LinkRequestCard({
    super.key,
    required this.request,
    required this.onAccept,
    required this.onDecline,
  });

  final TeamLinkRequest request;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return RequestCard(
      text: Text(requestSentence(l10n, request)),
      actions: [
        FilledButton(onPressed: onAccept, child: Text(l10n.linkRequestAccept)),
        OutlinedButton(
          onPressed: onDecline,
          child: Text(l10n.linkRequestDecline),
        ),
      ],
    );
  }
}
