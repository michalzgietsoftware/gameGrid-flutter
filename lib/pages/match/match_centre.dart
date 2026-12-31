import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../design/component_tokens.dart';
import '../../components/test_id.dart';
import '../../design/tokens.dart';
import '../../domain/match_display_status.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match.dart';
import '../../models/match_live.dart';
import '../../models/set_scores.dart';
import '../league/match_row.dart' show WalkoverBadge;

/// The centre column of the match page (S43, S86). Three looks, by [matchDisplayStatus]:
/// live (badge, sets won, the set in play and its points, the referee and statistics labels),
/// finished (score and set chips) and scheduled (the local date and time). The status text ends the
/// scheduled and finished looks.
class MatchCentre extends StatelessWidget {
  const MatchCentre({
    super.key,
    required this.match,
    this.live,
    this.awaitingConfirmation = false,
  });

  final Match match;

  /// The live row, or null while not live or not loaded yet. A live match without a row shows the
  /// badge and the labels only.
  final MatchLive? live;

  /// A referee result awaits the owner's decision (S107): the live score is shown with the
  /// "awaiting confirmation" label, and the standings do not count it yet.
  final bool awaitingConfirmation;

  @override
  Widget build(BuildContext context) {
    if (matchDisplayStatus(match) == MatchDisplayStatus.live) {
      return _LiveCentre(
        match: match,
        live: live,
        awaitingConfirmation: awaitingConfirmation,
      );
    }
    return _ResultCentre(match: match);
  }
}

/// The FINISHED look (score and set chips) and the SCHEDULED look (date and time).
class _ResultCentre extends StatelessWidget {
  const _ResultCentre({required this.match});

  final Match match;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final finished = match.status == MatchStatus.finished;
    final home = match.homeScore;
    final away = match.awayScore;
    if (finished && home != null && away != null) {
      final sets = match.setScores?.sets ?? const <SetScore>[];
      return Column(
        children: [
          TestId(
            'match-score',
            child: Semantics(
              label: l10n.matchScoreLabel('$home', '$away'),
              excludeSemantics: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$home:$away',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          if (sets.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _SetChips(sets: sets),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.matchStatusFinished, style: theme.textTheme.labelMedium),
          if (match.walkover) ...[
            const SizedBox(height: AppSpacing.xs),
            const WalkoverBadge(),
          ],
        ],
      );
    }
    final locale = Localizations.localeOf(context).toLanguageTag();
    final when = DateFormat.yMMMMEEEEd(locale)
        .add_Hm()
        .format(match.scheduledAt.toLocal());
    final statusLabel = finished
        ? l10n.matchStatusFinished
        : l10n.matchStatusScheduled;
    return Column(
      children: [
        Text(
          when,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(statusLabel, style: theme.textTheme.labelMedium),
      ],
    );
  }
}

/// The LIVE look (S86). The big score is the sets won; under it the set in play and its points, then
/// the sets already finished. Both sides are SMYLE home and away.
class _LiveCentre extends StatelessWidget {
  const _LiveCentre({
    required this.match,
    required this.live,
    required this.awaitingConfirmation,
  });

  final Match match;
  final MatchLive? live;
  final bool awaitingConfirmation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = live;
    return Column(
      children: [
        _LiveBadge(text: l10n.matchStatusLive),
        if (awaitingConfirmation) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.publicAwaitingConfirmation,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge,
          ),
        ],
        if (state != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            label: l10n.matchScoreLabel(
              '${state.homeSets}',
              '${state.awaySets}',
            ),
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${state.homeSets}:${state.awaySets}',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.matchLiveSet(state.currentSet),
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium,
          ),
          Semantics(
            label: l10n.matchScoreLabel(
              '${state.homePoints}',
              '${state.awayPoints}',
            ),
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${state.homePoints}:${state.awayPoints}',
                style: theme.textTheme.titleLarge,
              ),
            ),
          ),
          if (state.completedSets.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _SetChips(sets: state.completedSets),
          ],
        ],
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.matchLiveRefereeAssigned,
          textAlign: TextAlign.center,
          style: theme.textTheme.labelMedium,
        ),
        if (match.statsStatus == MatchStatsStatus.available) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.matchStatsAvailable,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium,
          ),
        ],
      ],
    );
  }
}

/// The status pill of a live match, in the primary colour.
class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: scheme.onPrimary),
        ),
      ),
    );
  }
}

/// The set chips of a match, wrapped; one chip per finished set.
class _SetChips extends StatelessWidget {
  const _SetChips({required this.sets});

  final List<SetScore> sets;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [for (final set in sets) _SetChip(set: set)],
    );
  }
}

/// One set as `home:away` in a pill like the status pill of the schedule. Read as the score
/// label, not as the raw text.
class _SetChip extends StatelessWidget {
  const _SetChip({required this.set});

  final SetScore set;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      label: l10n.matchScoreLabel('${set.home}', '${set.away}'),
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
          child: Text(
            '${set.home}:${set.away}',
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ),
      ),
    );
  }
}
