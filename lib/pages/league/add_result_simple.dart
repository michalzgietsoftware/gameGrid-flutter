import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../components/test_id.dart';
import '../../controllers/simple_result_controller.dart';
import '../../design/component_tokens.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match.dart';

/// The two entry forms of the result dialog (S36 set by set, S37 final score only). Each mode keeps
/// its own controller and state, so switching does not lose typed values.
enum ResultEntryMode { sets, finalScore }

/// Segmented control choosing the entry form (S37). [finalDisabled] greys out the final-score
/// segment (a match with set scores); a null [onChanged] disables the whole control.
class AddResultModeSelector extends StatelessWidget {
  const AddResultModeSelector({
    super.key,
    required this.mode,
    required this.finalDisabled,
    required this.onChanged,
  });

  final ResultEntryMode mode;
  final bool finalDisabled;
  final ValueChanged<ResultEntryMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SegmentedButton<ResultEntryMode>(
      showSelectedIcon: false,
      style: const ButtonStyle(
        minimumSize: WidgetStatePropertyAll(
          Size(0, AppComponentTokens.controlMinHeight),
        ),
      ),
      segments: [
        ButtonSegment(
          value: ResultEntryMode.sets,
          label: Text(l10n.resultModeSets),
        ),
        ButtonSegment(
          value: ResultEntryMode.finalScore,
          label: Text(l10n.resultModeFinal),
          enabled: !finalDisabled,
        ),
      ],
      selected: {mode},
      onSelectionChanged: onChanged == null
          ? null
          : (selection) => onChanged!(selection.first),
    );
  }
}

/// The six final scores as choice chips (S37). A chip shows `home:away`; the chip tap target is
/// padded to 48 dp. [enabled] false disables every chip.
class AddResultFinalScores extends StatelessWidget {
  const AddResultFinalScores({
    super.key,
    required this.selected,
    required this.enabled,
    required this.onSelect,
  });

  final FinalScore? selected;
  final bool enabled;
  final ValueChanged<FinalScore> onSelect;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final score in FinalScore.values)
          TestId(
            'final-${score.home}-${score.away}',
            child: ChoiceChip(
              key: ValueKey('final-${score.home}-${score.away}'),
              label: Text('${score.home}:${score.away}'),
              selected: selected == score,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: enabled ? (_) => onSelect(score) : null,
            ),
          ),
      ],
    );
  }
}

/// An info line with an icon, used for the locked notes of the dialog.
class AddResultNote extends StatelessWidget {
  const AddResultNote({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        ExcludeSemantics(
          child: Icon(
            Icons.info_outline,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}

/// Title, teams and kick-off of the match, shared by both modes of the result dialog (S36).
class AddResultHeader extends StatelessWidget {
  const AddResultHeader({super.key, required this.match});

  final Match match;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final when = match.scheduledAt.toLocal();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.resultDialogTitle, style: textTheme.titleLarge),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          '${match.homeTeam.name} ${l10n.matchVs} ${match.awayTeam.name}',
          style: textTheme.bodyLarge,
        ),
        Text(
          '${DateFormat.yMMMEd(locale).format(when)}, '
          '${DateFormat.Hm(locale).format(when)}',
          style: textTheme.bodyMedium,
        ),
      ],
    );
  }
}
