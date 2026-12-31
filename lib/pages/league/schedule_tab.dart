import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app_dependencies.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/match_referee_controller.dart';
import '../../controllers/schedule_list_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match.dart';
import '../match/result_approval_dialog.dart';
import 'add_result_dialog.dart';
import 'assign_referee_sheet.dart';
import 'clear_walkover_dialog.dart';
import 'correct_result_dialog.dart';
import 'match_row.dart';
import 'tab_scroll_view.dart';
import 'walkover_dialog.dart';

/// Schedule tab of the league page (S33): date-range filters, the match rows and the legend.
///
/// [controller] is created and loaded by the page. The loading, error (with retry) and empty states
/// come from the controller; a filter that hides every match shows its own message. The filters are
/// date fields that open the platform date picker, so they work with the keyboard too. The range
/// bounds keep "from" at or before "to".
///
/// S36: with [canEnterResults] a row tap opens the set-by-set result dialog. After a saved result the
/// list is refreshed silently (filter and list kept). [readOnly] (S45) shows the rows without a result
/// tap; the match links stay. With [onResultSaved] (S41) the tab only calls
/// the hook and the owner refreshes the list (the page bumps `LeagueRevision`, which refreshes this
/// list once); without it the tab refreshes itself.
class ScheduleTab extends StatelessWidget {
  const ScheduleTab({
    super.key,
    required this.controller,
    this.canEnterResults = false,
    this.canCorrectResults = false,
    this.onResultSaved,
    this.readOnly = false,
    this.referees,
    this.canAssignReferee = false,
  });

  /// Referee assignments of the league (S64): the avatar of each row. Null on the public page.
  final MatchRefereeController? referees;

  /// Whether the caller may pick the referee of a scheduled match (owner and admin, S64).
  final bool canAssignReferee;

  final ScheduleListController controller;

  /// Public read-only variant (S45): rows never open the result dialog.
  final bool readOnly;

  /// Whether the league accepts results (see `LeagueRules.canEnterResults`).
  final bool canEnterResults;

  /// Whether the caller may correct a FINISHED result (S69, owner only: `LeagueRules.canCorrectResultAsRole`).
  /// Without it a FINISHED row is not tappable.
  final bool canCorrectResults;

  /// Called after a result was saved. When set, the owner is responsible for refreshing [controller]
  /// (no second fetch here); when null the tab refreshes its own list before the call.
  final VoidCallback? onResultSaved;

  /// Opens the entry dialog (a match without a result) or the correction dialog (a FINISHED match) and,
  /// when it saved, reloads the list.
  Future<void> _enterResult(BuildContext context, Match match) async {
    final deps = Dependencies.of(context);
    final awaiting = controller.awaitingApproval.contains(match.id);
    final saved = awaiting
        ? await reviewPendingResult(
            context,
            matches: deps.matches,
            leagueId: controller.leagueId,
            match: match,
          )
        : match.status == MatchStatus.finished
        ? await showCorrectResultDialog(
            context,
            matches: deps.matches,
            leagueId: controller.leagueId,
            match: match,
          )
        : await showAddResultDialog(
            context,
            matches: deps.matches,
            leagueId: controller.leagueId,
            match: match,
          );
    if (!context.mounted) return;
    await _afterSave(context, saved);
  }

  /// After a dialog that may have changed a result: the hook, or a silent reload (the list stays on screen and the
  /// date filter is kept).
  Future<void> _afterSave(BuildContext context, bool saved) async {
    if (!saved || !context.mounted) return;
    final onSaved = onResultSaved;
    if (onSaved != null) {
      onSaved();
      return;
    }
    await controller.refresh();
  }

  /// Opens the walkover dialog and, when it saved, reloads the list like after a result (S160).
  Future<void> _walkover(BuildContext context, Match match) async {
    final saved = await showWalkoverDialog(
      context,
      schedule: controller,
      match: match,
    );
    if (!context.mounted) return;
    await _afterSave(context, saved);
  }

  /// Opens the clear walkover dialog (owner only) and, when it saved, reloads the list (S160).
  Future<void> _clearWalkover(BuildContext context, Match match) async {
    final saved = await showClearWalkoverDialog(
      context,
      schedule: controller,
      match: match,
    );
    if (!context.mounted) return;
    await _afterSave(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final referees = this.referees;
    return ListenableBuilder(
      listenable: referees == null
          ? controller
          : Listenable.merge([controller, referees]),
      builder: (context, _) {
        final error = controller.error;
        if (controller.state == ViewState.error && error != null) {
          return ErrorView(error: error, onRetry: controller.load);
        }
        if (controller.state == ViewState.idle ||
            controller.state == ViewState.loading) {
          return const LoadingView();
        }
        final range = controller.fullRange;
        if (range == null) return const _EmptySchedule();
        return _Content(
          controller: controller,
          fullRange: range,
          onMatchTap: !readOnly && (canEnterResults || canCorrectResults)
              ? (match) => _enterResult(context, match)
              : null,
          canOpen: (match) => match.status == MatchStatus.finished
              ? !readOnly && canCorrectResults
              : !readOnly && canEnterResults,
          onWalkover: !readOnly && canEnterResults
              ? (match) => _walkover(context, match)
              : null,
          onClearWalkover: !readOnly && canCorrectResults
              ? (match) => _clearWalkover(context, match)
              : null,
          readOnly: readOnly,
          referees: readOnly ? null : referees,
          canAssignReferee: canAssignReferee && !readOnly,
          awaiting: readOnly ? const <String>{} : controller.awaitingApproval,
        );
      },
    );
  }
}

class _EmptySchedule extends StatelessWidget {
  const _EmptySchedule();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Text(
        AppLocalizations.of(context).scheduleEmpty,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ),
  );
}

class _Content extends StatelessWidget {
  const _Content({
    required this.controller,
    required this.fullRange,
    required this.onMatchTap,
    required this.onWalkover,
    required this.onClearWalkover,
    required this.canOpen,
    required this.readOnly,
    required this.referees,
    required this.canAssignReferee,
    required this.awaiting,
  });

  final ScheduleListController controller;
  final DateTimeRange fullRange;
  final ValueChanged<Match>? onMatchTap;

  /// Opens the walkover dialog of a row (S160), or null when the caller may not record one.
  final ValueChanged<Match>? onWalkover;

  /// Opens the clear walkover dialog of a row (S160), or null when the caller is not the owner.
  final ValueChanged<Match>? onClearWalkover;
  final MatchRefereeController? referees;
  final bool canAssignReferee;
  final Set<String> awaiting;

  /// Whether the caller may open the dialog of this row (a FINISHED row needs the correction right).
  final bool Function(Match match) canOpen;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final filter = controller.filter ?? fullRange;
    final visible = controller.visible;
    return TabScrollView(
      // Pull to refresh reloads the matches silently; the filter stays.
      onRefresh: controller.refresh,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _DateField(
                      label: l10n.scheduleDateFrom,
                      value: filter.start,
                      onTap: () => _pick(
                        context,
                        initial: filter.start,
                        first: fullRange.start,
                        last: filter.end,
                        onPicked: (day) => controller.setFilter(
                          DateTimeRange(start: day, end: filter.end),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _DateField(
                      label: l10n.scheduleDateTo,
                      value: filter.end,
                      onTap: () => _pick(
                        context,
                        initial: filter.end,
                        first: filter.start,
                        last: fullRange.end,
                        onPicked: (day) => controller.setFilter(
                          DateTimeRange(start: filter.start, end: day),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              const _Legend(),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        ),
        if (visible.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _NoMatchesInRange(text: l10n.scheduleNoMatchesInRange),
          )
        else
          _MatchSliver(
            matches: visible,
            onMatchTap: onMatchTap,
            onWalkover: onWalkover,
            onClearWalkover: onClearWalkover,
            canOpen: canOpen,
            readOnly: readOnly,
            referees: referees,
            canAssignReferee: canAssignReferee,
            awaiting: awaiting,
          ),
      ],
    );
  }

  Future<void> _pick(
    BuildContext context, {
    required DateTime initial,
    required DateTime first,
    required DateTime last,
    required ValueChanged<DateTime> onPicked,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked != null) onPicked(picked);
  }
}

/// The filter hides every match: the text centred in the rest of the tab.
class _NoMatchesInRange extends StatelessWidget {
  const _NoMatchesInRange({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ),
  );
}

/// The match rows as one sliver list, with a gap between rows and a bottom inset.
class _MatchSliver extends StatelessWidget {
  const _MatchSliver({
    required this.matches,
    required this.onMatchTap,
    required this.onWalkover,
    required this.onClearWalkover,
    required this.canOpen,
    required this.readOnly,
    required this.referees,
    required this.canAssignReferee,
    required this.awaiting,
  });

  final List<Match> matches;
  final ValueChanged<Match>? onMatchTap;
  final ValueChanged<Match>? onWalkover;
  final ValueChanged<Match>? onClearWalkover;
  final bool Function(Match match) canOpen;
  final bool readOnly;
  final MatchRefereeController? referees;
  final bool canAssignReferee;
  final Set<String> awaiting;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    sliver: SliverList.builder(
      itemCount: matches.length,
      itemBuilder: (context, index) {
        final match = matches[index];
        return Padding(
          padding: EdgeInsets.only(
            bottom: index == matches.length - 1 ? 0 : AppSpacing.sm,
          ),
          child: MatchRow(
            match: match,
            onTap: onMatchTap == null || !canOpen(match)
                ? null
                : () => onMatchTap!(match),
            readOnly: readOnly,
            awaitingApproval: awaiting.contains(match.id),
            onWalkover:
                onWalkover == null ||
                    match.status != MatchStatus.scheduled ||
                    match.startedAt != null ||
                    awaiting.contains(match.id)
                ? null
                : () => onWalkover!(match),
            onClearWalkover:
                onClearWalkover == null ||
                    !match.walkover ||
                    match.status != MatchStatus.finished
                ? null
                : () => onClearWalkover!(match),
            referee: referees?.refereeFor(match.id),
            onReferee: canAssignReferee && match.status == MatchStatus.scheduled
                ? () => showAssignRefereeSheet(
                    context,
                    referees: referees!,
                    matchId: match.id,
                  )
                : null,
          ),
        );
      },
    ),
  );
}

/// Read-only date field: the label and the picked day, opened by a tap or the keyboard.
class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final DateTime value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
          suffixIcon: const Icon(Icons.calendar_today, size: 18),
        ),
        child: Text(DateFormat.yMMMd(locale).format(value)),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) => const Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.xs,
    children: [
      MatchStatusPill(MatchStatus.scheduled),
      MatchStatusPill(MatchStatus.finished),
    ],
  );
}
