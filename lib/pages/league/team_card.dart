import 'package:flutter/material.dart';

import '../../components/team_avatar.dart';
import '../../components/test_id.dart';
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

/// What an entry of the team overflow menu does.
enum _TeamAction { edit, delete, revoke, unlink, renew }

/// One team on the Teams tab (S26, `TeamCard`): a compact row with the logo (or the default brand
/// image), the name, the link badge and an overflow menu (S166) with Edit and Delete.
///
/// When [editable] is false Edit and Delete are disabled and show [frozenMessage] as the menu item's
/// subtitle. A null callback also disables its entry. The menu is the only action surface: every former
/// button is an entry.
///
/// S98: [link] shows a badge (linked or waiting for the manager). [canManageLink] (owner and admin)
/// adds Cancel request for a pending entry and Unlink for a linked one. The link actions are not
/// disabled by [editable]: a link change is metadata only. A viewer sees the badges only.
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

  /// Reason shown under the disabled Edit and Delete entries. Required in practice when [editable] is false.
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
    final reason = editable ? null : frozenMessage;
    final canEdit = editable && onEdit != null;
    final canDelete = editable && onDelete != null;
    return Card(
      margin: EdgeInsets.zero,
      color: declined ? theme.colorScheme.errorContainer : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: [
            TeamAvatar(logoUrl: team.logoUrl, size: _avatarSize),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TestId(
                    'team-name',
                    child: Text(
                      team.name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (declined)
                    TestId(
                      'team-link-declined',
                      child: Text(
                        l10n.teamLinkDeclinedNote,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    )
                  else if (link != TeamLinkState.none)
                    _linkBadge(l10n, link),
                ],
              ),
            ),
            PopupMenuButton<_TeamAction>(
              tooltip: l10n.teamActions,
              onSelected: (action) => switch (action) {
                _TeamAction.edit => onEdit?.call(),
                _TeamAction.delete => onDelete?.call(),
                _TeamAction.revoke => onRevoke?.call(),
                _TeamAction.unlink => onUnlink?.call(),
                _TeamAction.renew => onRenew?.call(),
              },
              itemBuilder: (context) => [
                _item(
                  _TeamAction.edit,
                  Icons.edit_outlined,
                  l10n.commonEdit,
                  enabled: canEdit,
                  reason: reason,
                ),
                _item(
                  _TeamAction.delete,
                  Icons.delete_outline,
                  l10n.commonDelete,
                  enabled: canDelete,
                  reason: reason,
                ),
                if (showRevoke)
                  _item(
                    _TeamAction.revoke,
                    Icons.close,
                    l10n.teamLinkRevoke,
                    enabled: onRevoke != null,
                  ),
                if (showUnlink)
                  _item(
                    _TeamAction.unlink,
                    Icons.link_off,
                    l10n.teamUnlink,
                    enabled: onUnlink != null,
                  ),
                if (showRenew)
                  _item(
                    _TeamAction.renew,
                    Icons.refresh,
                    l10n.teamLinkRenew,
                    enabled: onRenew != null,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// One menu entry; a disabled one keeps its [reason] as the subtitle.
  PopupMenuItem<_TeamAction> _item(
    _TeamAction action,
    IconData icon,
    String label, {
    required bool enabled,
    String? reason,
  }) {
    return PopupMenuItem<_TeamAction>(
      value: action,
      enabled: enabled,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(label),
        subtitle: !enabled && reason != null ? Text(reason) : null,
        enabled: enabled,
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
}
