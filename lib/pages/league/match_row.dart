import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app_dependencies.dart';
import '../../components/referee_avatar.dart';
import '../../components/team_avatar.dart';
import '../../components/test_id.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match.dart';
import '../../models/match_referee.dart';
import '../../router/routes.dart';

/// One match on the Schedule tab (S33): local date and time, home team, score or "vs" (with the set
/// list for a finished match), away team and the status pill. [onTap] opens the result dialog (S36);
/// null leaves the row without a tap target. A tappable row shows the labelled text button "Add
/// result" or "Edit result" on wide viewports (S166; an icon only on narrow ones) and is a button for
/// screen readers.
///
/// With `match.detailPages` on, an arrow button opens the public match page (S43). [readOnly] (S45,
/// the public league page) never has a result tap and always shows the arrow.
///
/// Date and time use the active locale. The layout holds at 320 dp: the header wraps, and the team
/// names wrap inside their half of the row.
class MatchRow extends StatelessWidget {
  const MatchRow({
    super.key,
    required this.match,
    this.onTap,
    this.readOnly = false,
    this.referee,
    this.onReferee,
    this.awaitingApproval = false,
    this.onWalkover,
    this.onClearWalkover,
  });

  final Match match;

  /// Opens the result dialog for this match, or null when results cannot be entered.
  final VoidCallback? onTap;

  /// Read-only variant for the public league page (S45): no result dialog, the match link is shown.
  final bool readOnly;

  /// The assigned referee, shown as an avatar (S64); null when the match has none or the list is not loaded.
  final MatchReferee? referee;

  /// Opens the referee picker (S64, owner and admin); null hides the entry.
  final VoidCallback? onReferee;

  /// A referee result of this match waits for the owner's decision (S107): the Awaiting approval badge.
  final bool awaitingApproval;

  /// Opens the walkover dialog (S160, owner and admin, a match without a result); null hides the entry.
  final VoidCallback? onWalkover;

  /// Opens the clear walkover dialog (S160, league owner only, a FINISHED walkover); null hides the entry.
  final VoidCallback? onClearWalkover;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final when = match.scheduledAt.toLocal();
    final finished = match.status == MatchStatus.finished;
    final hasResult =
        finished && match.homeScore != null && match.awayScore != null;
    final sets = match.setScores?.sets ?? const [];
    final wide = MediaQuery.sizeOf(context).width >= AppLayout.wideBreakpoint;
    final detailPages = readOnly || Dependencies.of(context).flags.detailPages;
    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${DateFormat.yMMMEd(locale).format(when)}, '
                '${DateFormat.Hm(locale).format(when)}',
                style: theme.textTheme.bodyMedium,
              ),
              MatchStatusPill(match.status),
              if (match.walkover) const WalkoverBadge(),
              if (awaitingApproval) const _AwaitingBadge(),
              if (referee != null) RefereeAvatar(referee: referee!),
              if (onReferee != null)
                IconButton(
                  tooltip: l10n.refereeAssign,
                  icon: const Icon(Icons.sports_outlined),
                  onPressed: onReferee,
                ),
              if (onWalkover != null)
                TestId(
                  'match-walkover-button',
                  child: IconButton(
                    tooltip: l10n.walkoverAction,
                    icon: const Icon(Icons.flag_outlined),
                    onPressed: onWalkover,
                  ),
                ),
              if (onClearWalkover != null)
                TestId(
                  'match-clear-walkover-button',
                  child: IconButton(
                    tooltip: l10n.walkoverClearAction,
                    icon: const Icon(Icons.undo),
                    onPressed: onClearWalkover,
                  ),
                ),
              if (onTap != null)
                // The row itself is the screen reader button with the same label (S166), so the
                // visible action is hidden from semantics.
                ExcludeSemantics(
                  child: wide
                      ? TextButton.icon(
                          onPressed: onTap,
                          icon: Icon(
                            hasResult ? Icons.edit_outlined : Icons.add,
                            size: AppLayout.feedbackIconSize / 2,
                          ),
                          label: Text(
                            hasResult
                                ? l10n.resultActionEdit
                                : l10n.resultActionAdd,
                          ),
                        )
                      : Icon(
                          hasResult ? Icons.edit_outlined : Icons.add,
                          size: AppLayout.feedbackIconSize / 2,
                        ),
                ),
              if (detailPages)
                TestId(
                  'match-detail-button',
                  child: IconButton(
                    tooltip: l10n.matchTitle(
                      match.homeTeam.name,
                      match.awayTeam.name,
                    ),
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: () => context.go(Routes.matchPath(match.id)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(child: _TeamSide(team: match.homeTeam, alignEnd: false)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Text(
                  hasResult
                      ? '${match.homeScore}:${match.awayScore}'
                      : l10n.matchVs,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(child: _TeamSide(team: match.awayTeam, alignEnd: true)),
            ],
          ),
          if (hasResult && sets.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              sets.map((set) => '${set.home}:${set.away}').join(', '),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
    final tap = onTap;
    return TestId(
      'match-row',
      child: Card(
        margin: EdgeInsets.zero,
        child: tap == null
            ? content
            : Semantics(
                button: true,
                label: hasResult ? l10n.resultActionEdit : l10n.resultActionAdd,
                child: InkWell(
                  borderRadius: BorderRadius.circular(
                    AppComponentTokens.surfaceRadius,
                  ),
                  onTap: tap,
                  child: content,
                ),
              ),
      ),
    );
  }
}

/// Team logo and name on one side of the score. The away side mirrors the home side.
class _TeamSide extends StatelessWidget {
  const _TeamSide({required this.team, required this.alignEnd});

  final MatchTeam team;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final name = Flexible(
      child: Text(
        team.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: alignEnd ? TextAlign.end : TextAlign.start,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
    final avatar = TeamAvatar(logoUrl: team.logoUrl, size: AppLayout.logoSize);
    return Row(
      mainAxisAlignment: alignEnd
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      children: alignEnd
          ? [name, const SizedBox(width: AppSpacing.xs), avatar]
          : [avatar, const SizedBox(width: AppSpacing.xs), name],
    );
  }
}

/// The Awaiting approval badge of a match with a pending referee result (S107): an hourglass and the
/// label, so it reads without colour.
class _AwaitingBadge extends StatelessWidget {
  const _AwaitingBadge();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: l10n.resultAwaitingApproval,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.tertiaryContainer,
          borderRadius: BorderRadius.circular(AppComponentTokens.chipRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.hourglass_top,
                size: 16,
                color: scheme.onTertiaryContainer,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                l10n.resultAwaitingApproval,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onTertiaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The "w.o." badge of a match that ended by a walkover (S160): in the schedule row and on the match page. Read as the
/// short text, so it needs no colour.
class WalkoverBadge extends StatelessWidget {
  const WalkoverBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return TestId(
      'walkover-badge',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(AppComponentTokens.chipRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Text(
            l10n.walkoverBadge,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.onSecondaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Status pill of a match: a coloured dot and the label, so the status reads without colour. Also
/// used by the legend on the Schedule tab.
class MatchStatusPill extends StatelessWidget {
  const MatchStatusPill(this.status, {super.key});

  final MatchStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (label, color) = switch (status) {
      MatchStatus.scheduled => (l10n.matchPlanned, AppColors.planned),
      MatchStatus.finished => (l10n.matchFinished, AppColors.finished),
    };
    final theme = Theme.of(context);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant(context),
          border: Border.all(color: AppColors.border(context)),
          borderRadius: BorderRadius.circular(AppComponentTokens.chipRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: const SizedBox(width: 8, height: 8),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textPrimary(context),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
