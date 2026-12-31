import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/snackbar_service.dart';
import '../../components/test_id.dart';
import '../../controllers/schedule_list_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match.dart';

/// Opens the walkover dialog of [match] (S160, owner and admin): the user picks the winning team, reads
/// "The match ends 3:0 for the team, every set 25:0." and confirms. The database writes the result
/// ([ScheduleListController.recordWalkover]).
///
/// The score in the text comes from the effective match rules, read first ([ScheduleListController.setsToWin]): 3:0 in
/// best of 5, 2:0 in best of 3. When the rules cannot be read the text leaves the score out (the database still writes
/// the right one).
///
/// Completes with true when the walkover was recorded (the success snackbar is shown here, on a messenger captured
/// before the route opens) and false when the dialog was closed without it. A failure (a started match, no right)
/// keeps the dialog open with the message inline.
Future<bool> showWalkoverDialog(
  BuildContext context, {
  required ScheduleListController schedule,
  required Match match,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final rules = await schedule.setsToWin(match.id);
  if (!context.mounted) return false;
  final setsToWin = rules is Ok<int> ? rules.value : null;
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) =>
        WalkoverDialog(schedule: schedule, match: match, setsToWin: setsToWin),
  );
  if (saved != true) return false;
  const SnackbarService().showSuccessOn(messenger, l10n.resultSaved);
  return true;
}

/// The walkover form: the winner choice, the confirmation text and Cancel / Walkover. While the request is in
/// flight the buttons are disabled and the dialog cannot be dismissed.
class WalkoverDialog extends StatefulWidget {
  const WalkoverDialog({
    super.key,
    required this.schedule,
    required this.match,
    required this.setsToWin,
  });

  final ScheduleListController schedule;
  final Match match;

  /// The sets a winner needs, or null when the match rules could not be read (the text then has no score).
  final int? setsToWin;

  @override
  State<WalkoverDialog> createState() => _WalkoverDialogState();
}

class _WalkoverDialogState extends State<WalkoverDialog> {
  String? _winnerId;
  bool _pending = false;
  String? _failure;

  MatchTeam? get _winner {
    final match = widget.match;
    if (_winnerId == match.homeTeam.id) return match.homeTeam;
    if (_winnerId == match.awayTeam.id) return match.awayTeam;
    return null;
  }

  /// `3:0` when the home team wins, `0:3` when the away team wins (home first, like the match score).
  String _score(MatchTeam winner) {
    final homeWins = winner.id == widget.match.homeTeam.id;
    final sets = widget.setsToWin;
    return homeWins ? '$sets:0' : '0:$sets';
  }

  Future<void> _confirm() async {
    final winner = _winner;
    if (winner == null || _pending) return;
    setState(() {
      _pending = true;
      _failure = null;
    });
    final result = await widget.schedule.recordWalkover(
      widget.match.id,
      winner.id,
    );
    if (!mounted) return;
    switch (result) {
      case Ok<Match>():
        Navigator.of(context).pop(true);
      case Err<Match>(:final error):
        setState(() {
          _pending = false;
          _failure = appErrorMessage(context, error);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final match = widget.match;
    final winner = _winner;
    return PopScope(
      canPop: !_pending,
      child: AlertDialog(
        title: Text(l10n.walkoverTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.walkoverWinner, style: theme.textTheme.titleSmall),
              RadioGroup<String>(
                groupValue: _winnerId,
                onChanged: (value) {
                  if (!_pending) setState(() => _winnerId = value);
                },
                child: Column(
                  children: [
                    for (final team in [match.homeTeam, match.awayTeam])
                      TestId(
                        'walkover-winner-${team.id}',
                        child: RadioListTile<String>(
                          value: team.id,
                          enabled: !_pending,
                          contentPadding: EdgeInsets.zero,
                          title: Text(team.name),
                        ),
                      ),
                  ],
                ),
              ),
              if (winner != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  widget.setsToWin == null
                      ? l10n.walkoverBodyNoScore(winner.name)
                      : l10n.walkoverBody(_score(winner), winner.name),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              if (_failure != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _failure!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _pending ? null : () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancel),
          ),
          TestId(
            'walkover-confirm',
            child: FilledButton(
              onPressed: winner == null || _pending ? null : _confirm,
              child: Text(l10n.walkoverAction),
            ),
          ),
        ],
      ),
    );
  }
}
