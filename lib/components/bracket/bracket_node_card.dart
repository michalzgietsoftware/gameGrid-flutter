import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../team_avatar.dart';
import 'bracket_connectors_painter.dart';
import 'bracket_node_view.dart';

const double _avatarSize = 20;
const double _checkSize = 14;

/// One node of the bracket (S153): two team rows (logo, name or placeholder label, sets won, the
/// winner in bold with a check mark) and a footer line (time and court, live, finished, w.o.).
/// One semantics node with the full label; tappable only when the node has a match.
class BracketNodeCard extends StatelessWidget {
  const BracketNodeCard({
    super.key,
    required this.node,
    required this.size,
    this.onOpenMatch,
  });

  final BracketNodeView node;

  /// Places of the whole bracket (labels of "Winner QF2" need it).
  final int size;
  final void Function(String matchId)? onOpenMatch;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final matchId = node.matchId;
    // hasMatch implies a non-null matchId; the null check lets Dart promote the local.
    final VoidCallback? onTap =
        node.hasMatch && matchId != null && onOpenMatch != null
        ? () => onOpenMatch!(matchId)
        : null;
    final isBye = node.state == BracketNodeState.bye;
    final isLive = node.state == BracketNodeState.live;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      side: BorderSide(
        color: isLive
            ? AppColors.accentPrimary(context)
            : AppColors.border(context),
        width: isLive ? 2 : 1,
      ),
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: bracketNodeSemantics(l, size, node),
      button: onTap != null,
      onTap: onTap,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: BracketLayout.maxTextScale,
        child: Material(
          color: isBye
              ? AppColors.surfaceVariant(context)
              : AppColors.surface(context),
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(
              children: [
                Expanded(
                  child: _SideRow(side: node.home, size: size),
                ),
                Divider(height: 1, color: AppColors.divider(context)),
                Expanded(
                  child: _SideRow(side: node.away, size: size),
                ),
                SizedBox(
                  height: BracketLayout.footerHeight,
                  child: _Footer(node: node),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SideRow extends StatelessWidget {
  const _SideRow({required this.side, required this.size});

  final BracketSideView side;
  final int size;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final hasTeam = side.teamName != null;
    final style = (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
      fontWeight: side.isWinner ? FontWeight.w700 : FontWeight.w400,
      fontStyle: hasTeam ? FontStyle.normal : FontStyle.italic,
      color: hasTeam
          ? AppColors.textPrimary(context)
          : AppColors.textSecondary(context),
    );
    final sets = side.sets;
    // The card shows the short placeholder ("Winner QF2", "A1"); the full text is the tooltip.
    final label = bracketSideLabel(l, size, side, short: true);
    final tooltip = hasTeam ? null : bracketSideLabel(l, size, side);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Row(
        children: [
          if (hasTeam) ...[
            TeamAvatar(logoUrl: side.logoUrl, size: _avatarSize),
            const SizedBox(width: AppSpacing.xs),
          ],
          Expanded(child: _label(label, style, tooltip)),
          if (side.isWinner)
            Icon(
              Icons.check,
              size: _checkSize,
              color: AppColors.textPrimary(context),
            ),
          if (sets != null)
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.xs),
              child: Text('$sets', style: style),
            ),
        ],
      ),
    );
  }
}

/// The row text; a placeholder row ([full] set) carries its full text as a tooltip.
Widget _label(String label, TextStyle style, String? full) {
  final text = Text(
    label,
    style: style,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
  return full == null ? text : Tooltip(message: full, child: text);
}

class _Footer extends StatelessWidget {
  const _Footer({required this.node});

  final BracketNodeView node;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final at = node.scheduledAt;
    final court = node.court;
    String? time() => at == null
        ? null
        : MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(at.toLocal()),
            alwaysUse24HourFormat: true,
          );
    final courtText = court == null || court.isEmpty
        ? null
        : l.bracketCourt(court);
    final parts = switch (node.state) {
      BracketNodeState.scheduled => [time(), courtText],
      BracketNodeState.live => [l.matchStatusLive, courtText],
      BracketNodeState.finished => [l.matchFinished],
      BracketNodeState.walkover => [l.walkoverBadge],
      BracketNodeState.placeholder || BracketNodeState.bye => <String?>[],
    }.whereType<String>().join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          parts,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppColors.textSecondary(context),
            fontWeight: node.state == BracketNodeState.live
                ? FontWeight.w700
                : FontWeight.w400,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
