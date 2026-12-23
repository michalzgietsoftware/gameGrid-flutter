import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../components/app_error_message.dart';
import '../../components/loading_view.dart';
import '../../controllers/league_revision.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/result_approval_controller.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match.dart';
import '../../models/result_proposal.dart';
import '../../services/match_service.dart';
import '../league/add_result_dialog.dart';

/// How the approval dialog ended (S107). Null means it was closed without a decision.
enum ResultReviewOutcome { approved, rejected }

/// Opens the pending referee result of [match] for the owner or admin (S107). Approve counts the result
/// and returns true. Reject closes the approval, shows the "enter the correct result" text and opens the
/// normal result dialog (S36); returns true when that dialog saved. Null or no decision returns false.
///
/// The controller lives for this call only; its revision is local, so the caller refreshes its own
/// data from the returned value (the league page through onResultSaved, the match page through detail).
Future<bool> reviewPendingResult(
  BuildContext context, {
  required MatchService matches,
  required String leagueId,
  required Match match,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final revision = LeagueRevision();
  final controller = ResultApprovalController(match.id, matches, revision);
  try {
    final outcome = await showDialog<ResultReviewOutcome>(
      context: context,
      builder: (_) =>
          _ResultApprovalDialog(controller: controller, match: match),
    );
    if (outcome == null) return false;
    if (outcome == ResultReviewOutcome.approved) return true;
    messenger?.showSnackBar(
      SnackBar(content: Text(l10n.resultRejectedEnterManually)),
    );
    if (!context.mounted) return false;
    return await showAddResultDialog(
      context,
      matches: matches,
      leagueId: leagueId,
      match: match,
    );
  } finally {
    controller.dispose();
    revision.dispose();
  }
}

/// The approval view: the referee, the time, the score and sets (read only), an optional reason for a
/// rejection, and the Reject and Approve actions. The controller is owned by [reviewPendingResult].
class _ResultApprovalDialog extends StatefulWidget {
  const _ResultApprovalDialog({required this.controller, required this.match});

  final ResultApprovalController controller;
  final Match match;

  @override
  State<_ResultApprovalDialog> createState() => _ResultApprovalDialogState();
}

class _ResultApprovalDialogState extends State<_ResultApprovalDialog> {
  final TextEditingController _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.controller.load();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _decide(ResultReviewOutcome outcome) async {
    final controller = widget.controller;
    final result = outcome == ResultReviewOutcome.approved
        ? await controller.approve()
        : await controller.reject(reason: _reason.text);
    if (!mounted || result is Err<void>) return;
    Navigator.of(context).pop(outcome);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final proposal = controller.proposal;
        final busy = controller.isActing;
        final canDecide = proposal != null && !busy;
        return AlertDialog(
          title: Text(l10n.resultApprovalTitle),
          content: SingleChildScrollView(
            child: _Body(
              match: widget.match,
              proposal: proposal,
              loading: controller.state == ViewState.loading,
              loadError: controller.error,
              actionError: controller.actionError,
              reason: _reason,
              enabled: !busy,
            ),
          ),
          actions: [
            TextButton(
              onPressed: canDecide
                  ? () => _decide(ResultReviewOutcome.rejected)
                  : null,
              child: Text(l10n.resultReject),
            ),
            FilledButton(
              onPressed: canDecide
                  ? () => _decide(ResultReviewOutcome.approved)
                  : null,
              child: Text(l10n.resultApprove),
            ),
          ],
        );
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.match,
    required this.proposal,
    required this.loading,
    required this.loadError,
    required this.actionError,
    required this.reason,
    required this.enabled,
  });

  final Match match;
  final ResultProposal? proposal;
  final bool loading;
  final AppError? loadError;
  final AppError? actionError;
  final TextEditingController reason;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    if (loading) return const LoadingView();
    final load = loadError;
    if (load != null) {
      return Text(appErrorMessage(context, load));
    }
    final value = proposal;
    if (value == null) {
      return Text(l10n.conflictResultNotPending);
    }
    final locale = Localizations.localeOf(context).toLanguageTag();
    final when = DateFormat.yMMMd(locale)
        .add_Hm()
        .format(value.submittedAt.toLocal());
    final name = value.refereeName;
    final sets = value.setScores.sets
        .map((set) => '${set.home}:${set.away}')
        .join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name == null
              ? l10n.resultProposalByUnnamed(when)
              : l10n.resultProposalBy(name, when),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          '${match.homeTeam.name} ${value.homeScore}:${value.awayScore} '
          '${match.awayTeam.name}',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (sets.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            sets,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: reason,
          enabled: enabled,
          maxLength: 500,
          decoration: InputDecoration(labelText: l10n.resultRejectReason),
        ),
        if (actionError case final error?) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            appErrorMessage(context, error),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
      ],
    );
  }
}
