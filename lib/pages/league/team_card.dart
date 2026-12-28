import 'package:flutter/material.dart';

import '../../components/team_avatar.dart';
import '../../components/test_id.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team.dart';
import '../../models/team_link_request.dart';

/// Edge length of the logo circle on the card.
const double _avatarSize = 40;

/// Icon size of the link badge.
const double _badgeIconSize = 18;

/// Link state of a league entry (S98): linked to a team profile, a pending request, neither, or a
/// declined invitation (S140).
enum TeamLinkState { none, linked, pending, declined }

/// The link state of [team]: declined when its invitation was declined (S140, it wins), linked when it
/// has a team profile, pending when [pendingByTeam] holds a request for it, otherwise none.
TeamLinkState teamLinkStateOf(
  Team team,
  Map<String, TeamLinkRequest> pendingByTeam,
) {
  if (team.isDeclined) return TeamLinkState.declined;
  if (team.teamProfileId != null) return TeamLinkState.linked;
  if (pendingByTeam.containsKey(team.id)) return TeamLinkState.pending;
  return TeamLinkState.none;
}

/// One team on the Teams tab (S26, `TeamCard`): logo (or the default brand image), name, and the
/// Edit and Delete buttons.
///
/// When [editable] is false both buttons are disabled and show [frozenMessage] as a tooltip (a
/// long press on touch). The callbacks are null-safe: a null callback also disables its button.
///
/// S98: [link] shows a badge (linked or waiting for the manager). [canManageLink] (owner and admin)
/// adds Cancel request for a pending entry and Unlink for a linked one. The link actions are not
/// disabled by [editable]: a link change is metadata only. A viewer sees the badges only. With
/// [TeamLinkState.none] the card is the same as before S98.
///
/// S140: a declined entry is a red card (`errorContainer`) with the decline note for everyone, and
/// Renew invitation for owner and admin ([onRenew]).
class TeamCard extends StatelessWidget {
  const TeamCard({
    super.key,
    required this.team,
    required this.editable,
    this.frozenMessage,
    this.onEdit,
    this.onDelete,
    this.link = TeamLinkState.none,
    this.canManageLink = false,
    this.onRevoke,
    this.onUnlink,
    this.onRenew,
  });

  final Team team;
  final bool editable;

  /// Tooltip for the disabled buttons. Required in practice when [editable] is false.
  final String? frozenMessage;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  /// The link state of the entry (S98).
  final TeamLinkState link;

  /// Owner and admin may cancel a pending request and unlink a linked entry.
  final bool canManageLink;
  final VoidCallback? onRevoke;
  final VoidCallback? onUnlink;

  /// Renews a declined invitation (S140); shown for owner and admin only.
  final VoidCallback? onRenew;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final declined = link == TeamLinkState.declined;
    final showRevoke = canManageLink && link == TeamLinkState.pending;
    final showUnlink = canManageLink && link == TeamLinkState.linked;
    final showRenew = canManageLink && declined;
    return Card(
      margin: EdgeInsets.zero,
      color: declined ? theme.colorScheme.errorContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(AppComponentTokens.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TeamAvatar(logoUrl: team.logoUrl, size: _avatarSize),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TestId(
                    'team-name',
                    child: Text(
                      team.name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            if (declined) ...[
              const SizedBox(height: AppSpacing.xs),
              TestId(
                'team-link-declined',
                child: Text(
                  l10n.teamLinkDeclinedNote,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ] else if (link != TeamLinkState.none) ...[
              const SizedBox(height: AppSpacing.xs),
              _linkBadge(l10n, link),
            ],
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.xs,
              children: [
                _guarded(
                  TextButton.icon(
                    onPressed: editable ? onEdit : null,
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(l10n.commonEdit),
                  ),
                ),
                _guarded(
                  TextButton.icon(
                    onPressed: editable ? onDelete : null,
                    icon: const Icon(Icons.delete_outline),
                    label: Text(l10n.commonDelete),
                  ),
                ),
                if (showRevoke)
                  TextButton.icon(
                    onPressed: onRevoke,
                    icon: const Icon(Icons.close),
                    label: Text(l10n.teamLinkRevoke),
                  ),
                if (showUnlink)
                  TextButton.icon(
                    onPressed: onUnlink,
                    icon: const Icon(Icons.link_off),
                    label: Text(l10n.teamUnlink),
                  ),
                if (showRenew)
                  TextButton.icon(
                    onPressed: onRenew,
                    icon: const Icon(Icons.refresh),
                    label: Text(l10n.teamLinkRenew),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The badge of a linked or pending entry (S98).
  Widget _linkBadge(AppLocalizations l10n, TeamLinkState state) {
    final linked = state == TeamLinkState.linked;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TestId(
        linked ? 'team-link-linked' : 'team-link-pending',
        child: Chip(
          avatar: Icon(
            linked ? Icons.link : Icons.schedule,
            size: _badgeIconSize,
          ),
          label: Text(
            linked ? l10n.teamLinkedBadge : l10n.teamLinkPendingBadge,
          ),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }

  /// Wraps a button in the frozen tooltip when the team cannot be changed.
  Widget _guarded(Widget button) {
    final message = frozenMessage;
    if (editable || message == null) return button;
    return Tooltip(message: message, child: button);
  }
}
