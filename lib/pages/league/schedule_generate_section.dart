import 'dart:async';

import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/snackbar_service.dart';
import '../../components/test_id.dart';
import '../../controllers/schedule_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/league_rules.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/league.dart';
import 'schedule_info_tooltip.dart';
import 'schedule_options_dialog.dart';

/// How long the inline success message stays on the Teams tab (S32).
const Duration scheduleSuccessDuration = Duration(seconds: 5);

/// Key of the inline success message (tests find it apart from the snackbar with the same text).
const ValueKey<String> scheduleSuccessKey = ValueKey(
  'schedule-success-message',
);

/// Minimum number of teams for a schedule (legacy rule, S31 preconditions).
const int _minTeams = 4;

/// The Generate schedule button (outlined, S166), its info button and the notices under them (S32, TAB-TEAMS).
///
/// Enabled iff `LeagueRules.canGenerateSchedule` and not generating. With fewer than 4 teams a blue
/// box says how many are missing (unless the header's readiness notice already says it, S166). When the league state blocks team changes, the reason is the
/// visible text the Teams tab already shows under Add (S26); the disabled button repeats it as a
/// tooltip, so no second copy is drawn. The button opens the schedule options dialog (S84); the
/// dialog sends the request and shows its failures. Success (a count from the dialog): a snackbar
/// on the messenger captured before the dialog, a green inline message for
/// [scheduleSuccessDuration], then [onCreated] (the page switches to the Schedule tab and reloads
/// the league).
///
/// The inline timer is a plain [Timer]: under `testWidgets` it runs on the fake clock, and it is
/// cancelled on dispose.
class ScheduleGenerateSection extends StatefulWidget {
  const ScheduleGenerateSection({
    super.key,
    required this.league,
    required this.teamCount,
    required this.teamsReady,
    required this.rules,
    required this.schedule,
    required this.onCreated,
    this.leading,
    this.readinessNoticeShown = false,
  });

  final League league;

  /// Teams in the list.
  final int teamCount;

  /// False while the teams are loading or failed; no "at least 4" box is shown then.
  final bool teamsReady;
  final LeagueRules rules;
  final ScheduleController schedule;

  /// Called after a successful generation, once the inline message is shown.
  final VoidCallback onCreated;

  /// Extra widget at the start of the button row (the Teams tab puts Add team here, S162).
  final Widget? leading;

  /// The league header already shows the start readiness notice (S166): the blue min-teams box is
  /// left out so the page does not say the same thing twice.
  final bool readinessNoticeShown;

  @override
  State<ScheduleGenerateSection> createState() =>
      _ScheduleGenerateSectionState();
}

class _ScheduleGenerateSectionState extends State<ScheduleGenerateSection> {
  Timer? _successTimer;
  String? _successText;

  @override
  void dispose() {
    _successTimer?.cancel();
    super.dispose();
  }

  Future<void> _generate() async {
    final l10n = AppLocalizations.of(context);
    // Captured before the dialog: the snackbar must outlive a tab switch.
    final messenger = ScaffoldMessenger.of(context);
    final leagueId = widget.league.id;
    final result = await showScheduleOptionsDialog(
      context,
      schedule: widget.schedule,
      leagueId: leagueId,
      leagueStartDay: widget.league.startDate.toLocal(),
      teamCount: widget.teamCount,
    );
    final count = result?.valueOrNull;
    if (count == null) return;
    // The page keys this section by league id, so a changed league disposes it; the id check also
    // covers a result that arrives for a league the user has already left (no banner, no navigation).
    if (!mounted || widget.league.id != leagueId) return;
    final text = l10n.scheduleGenerated(count);
    const SnackbarService().showSuccessOn(messenger, text);
    _showSuccess(text);
    widget.onCreated();
  }

  void _showSuccess(String text) {
    _successTimer?.cancel();
    setState(() => _successText = text);
    _successTimer = Timer(scheduleSuccessDuration, () {
      if (mounted) setState(() => _successText = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: widget.schedule,
      builder: (context, _) {
        final busy = widget.schedule.isGenerating;
        final canGenerate =
            widget.rules.canGenerateSchedule(widget.league, widget.teamCount) &&
            !busy;
        final blocker = widget.rules.teamChangeBlocker(widget.league);
        final blockerText = blocker == null
            ? null
            : appErrorMessage(context, Conflict(blocker));
        final showMinTeams = widget.teamsReady && widget.teamCount < _minTeams;
        final minTeamsText = showMinTeams
            ? l10n.scheduleMinTeams(widget.teamCount)
            : null;
        // Why the disabled button is disabled: the state blocker first, then the team count.
        final hint = canGenerate ? null : (blockerText ?? minTeamsText);

        final button = TestId(
          'generate-schedule-button',
          child: OutlinedButton.icon(
            onPressed: canGenerate ? _generate : null,
            icon: const Icon(Icons.event_note),
            label: Text(busy ? l10n.scheduleGenerating : l10n.scheduleGenerate),
          ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (widget.leading != null) widget.leading!,
                const ScheduleInfoTooltip(),
                hint == null ? button : Tooltip(message: hint, child: button),
              ],
            ),
            if (minTeamsText != null && !widget.readinessNoticeShown) ...[
              const SizedBox(height: AppSpacing.sm),
              _InfoBox(text: minTeamsText),
            ],
            if (_successText case final successText?) ...[
              const SizedBox(height: AppSpacing.sm),
              _SuccessBanner(key: scheduleSuccessKey, text: successText),
            ],
          ],
        );
      },
    );
  }
}

/// Blue information box (S32): accent border and a light tint of the accent.
class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentPrimary(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        border: Border.all(color: accent),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: accent),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

/// Green inline success message. White text on the fixed success colour (same pair as the snackbar),
/// so it reads the same in light and dark themes.
class _SuccessBanner extends StatelessWidget {
  const _SuccessBanner({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.sm),
    decoration: BoxDecoration(
      color: AppColors.success,
      borderRadius: BorderRadius.circular(AppRadius.md),
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: AppColors.onSuccess),
    ),
  );
}
