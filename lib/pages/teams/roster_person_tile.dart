import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/team_person.dart';
import 'team_messages.dart';

/// One person of the roster in the team editor (S97): name and nickname, the roles and, for a
/// player, the number and position. Tap edits; the trailing button deletes (the page confirms).
///
/// [staffView] (S136) is the Staff list: the staff roles only, no number, position or captain, so a
/// player-statistician shows as a statistician there.
class RosterPersonTile extends StatelessWidget {
  const RosterPersonTile({
    super.key,
    required this.person,
    required this.onEdit,
    required this.onDelete,
    this.staffView = false,
  });

  final TeamPerson person;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final bool staffView;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = '${person.firstName} ${person.lastName}';
    final details = [
      if (!staffView && person.jerseyNumber != null) '#${person.jerseyNumber}',
      if (!staffView && person.position != null)
        positionLabel(l10n, person.position!),
      for (final role in person.roles)
        if (staffView ? role.isStaff : role != TeamRole.player)
          teamRoleLabel(l10n, role),
    ];
    return Card(
      child: ListTile(
        onTap: onEdit,
        title: Row(
          children: [
            Flexible(child: Text(name)),
            if (person.isAccountLinked) ...[
              const SizedBox(width: AppSpacing.xs),
              Tooltip(
                message: l10n.staffLinkLinkedBadge,
                child: Semantics(
                  label: l10n.staffLinkLinkedBadge,
                  child: Icon(
                    Icons.account_circle_outlined,
                    size: AppSpacing.lg,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(
          [
            if (person.alias != null) person.alias!,
            if (details.isNotEmpty) details.join(' · '),
          ].join('\n'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: l10n.commonDelete,
          onPressed: onDelete,
        ),
      ),
    );
  }
}
