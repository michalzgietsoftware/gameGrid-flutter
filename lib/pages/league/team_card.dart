import 'package:flutter/material.dart';

import '../../components/team_avatar.dart';
import '../../components/test_id.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team.dart';

/// One team on the Teams tab (S26, `TeamCard`): logo (or the default brand image), name, and the
/// Edit and Delete buttons.
///
/// When [editable] is false both buttons are disabled and show [frozenMessage] as a tooltip (a
/// long press on touch). The callbacks are null-safe: a null callback also disables its button.
/// Edge length of the logo circle on the card.
const double _avatarSize = 40;

class TeamCard extends StatelessWidget {
  const TeamCard({
    super.key,
    required this.team,
    required this.editable,
    this.frozenMessage,
    this.onEdit,
    this.onDelete,
  });

  final Team team;
  final bool editable;

  /// Tooltip for the disabled buttons. Required in practice when [editable] is false.
  final String? frozenMessage;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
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
              ],
            ),
          ],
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
