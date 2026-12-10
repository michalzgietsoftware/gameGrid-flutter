import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/test_id.dart';
import '../../controllers/schedule_controller.dart';
import '../../controllers/schedule_options_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import 'schedule_options_form.dart';

/// Opens the schedule options dialog (S84) for the league [leagueId].
///
/// The controller is created here with [now] (device clock), the league start day and the team
/// count, and disposed when the dialog closes. Resolves to the `Result<int>` of the generation
/// when the dialog succeeded, or to null when it was cancelled or dismissed (no request sent).
Future<Result<int>?> showScheduleOptionsDialog(
  BuildContext context, {
  required ScheduleController schedule,
  required String leagueId,
  required DateTime? leagueStartDay,
  required int teamCount,
  DateTime Function() now = DateTime.now,
}) async {
  final controller = ScheduleOptionsController(
    now: now,
    leagueStartDay: leagueStartDay,
    teamCount: teamCount,
  );
  return showDialog<Result<int>>(
    context: context,
    builder: (_) => ScheduleOptionsDialog(
      controller: controller,
      schedule: schedule,
      leagueId: leagueId,
    ),
  );
}

/// The schedule options dialog (S84): title, scrolling form, and the actions (Cancel, Generate)
/// that stay visible. Generate calls `ScheduleController.generate`; success pops with the result,
/// failure keeps the dialog open with the mapped error. Back and the barrier are blocked while a
/// request is in flight.
///
/// The dialog owns [controller] and disposes it with its State, after the close animation. It
/// listens only to [controller] and tracks the request itself: the page that owns [schedule] may
/// be gone by the time the route leaves the screen (the success flow switches tabs).
class ScheduleOptionsDialog extends StatefulWidget {
  const ScheduleOptionsDialog({
    super.key,
    required this.controller,
    required this.schedule,
    required this.leagueId,
  });

  final ScheduleOptionsController controller;
  final ScheduleController schedule;
  final String leagueId;

  @override
  State<ScheduleOptionsDialog> createState() => _ScheduleOptionsDialogState();
}

class _ScheduleOptionsDialogState extends State<ScheduleOptionsDialog> {
  bool _busy = false;
  String? _failureText;

  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() {
      _busy = true;
      _failureText = null;
    });
    final result = await widget.schedule.generate(
      widget.leagueId,
      widget.controller.options,
    );
    if (!mounted) return;
    switch (result) {
      case Ok<int>():
        Navigator.of(context).pop(result);
      case Err<int>(:final error):
        setState(() {
          _busy = false;
          _failureText = appErrorMessage(context, error);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final materialL10n = MaterialLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final busy = _busy;
        final canGenerate = widget.controller.canGenerate && !busy;
        return PopScope(
          canPop: !busy,
          child: Semantics(
            explicitChildNodes: true,
            scopesRoute: true,
            namesRoute: true,
            label: l10n.scheduleOptionsTitle,
            child: Dialog(
              insetPadding: const EdgeInsets.all(AppSpacing.md),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.scheduleOptionsTitle,
                          style: textTheme.titleLarge,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ScheduleOptionsForm(
                                controller: widget.controller,
                              ),
                              if (_failureText case final failure?) ...[
                                const SizedBox(height: AppSpacing.sm),
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    failure,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: scheme.error,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: Text(materialL10n.cancelButtonLabel),
                          ),
                          TestId(
                            'schedule-options-submit',
                            child: FilledButton(
                              onPressed: canGenerate ? _generate : null,
                              child: Text(
                                busy
                                    ? l10n.scheduleGenerating
                                    : l10n.scheduleGenerate,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
