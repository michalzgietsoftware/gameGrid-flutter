import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../components/app_error_message.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/dashboard_sections_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/match_referee.dart';
import '../../models/my_referee_assignment.dart';
import '../../router/routes.dart';
import 'dashboard_section_frame.dart';

/// My refereeing summary on the dashboard (S139): the pending and next confirmed assignments, a link to
/// the full My refereeing page, and Confirm and Decline on the pending ones (the S106 actions).
class RefereeingSection extends StatelessWidget {
  const RefereeingSection({super.key, required this.controller});

  final DashboardSectionsController controller;

  Future<void> _answer(
    BuildContext context,
    String matchId, {
    required bool accept,
  }) async {
    final result = await controller.respond(matchId, accept: accept);
    if (result case Err<void>(:final error) when context.mounted) {
      const SnackbarService().showError(
        context,
        appErrorMessage(context, error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilds on its own when the section's data or state changes.
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _content(context),
    );
  }

  Widget _content(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DashboardSectionFrame(
      title: l10n.dashboardSectionRefereeing,
      state: controller.stateOf(DashboardSection.refereeing),
      error: controller.errorOf(DashboardSection.refereeing),
      onRetry: () => controller.retry(DashboardSection.refereeing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (controller.assignmentsPreview.isEmpty)
            Text(l10n.dashboardRefereeingEmpty),
          for (final match in controller.assignmentsPreview)
            _AssignmentTile(
              match: match,
              busy: controller.isBusy(match.matchId),
              onConfirm: () => _answer(context, match.matchId, accept: true),
              onDecline: () => _answer(context, match.matchId, accept: false),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => context.go(Routes.myRefereeing),
              child: Text(l10n.dashboardAllAssignments),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }
}

/// One assignment: the teams, the league and the time, with the answer buttons while it is pending.
class _AssignmentTile extends StatelessWidget {
  const _AssignmentTile({
    required this.match,
    required this.busy,
    required this.onConfirm,
    required this.onDecline,
  });

  final MyRefereeAssignment match;
  final bool busy;
  final VoidCallback onConfirm;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final when = DateFormat.yMMMEd(l10n.localeName)
        .add_Hm()
        .format(match.scheduledAt.toLocal());
    final pending = match.status == RefereeStatus.pending;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${match.homeTeamName} ${l10n.matchVs} ${match.awayTeamName}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text('${match.leagueName} · $when'),
            if (pending) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  FilledButton(
                    onPressed: busy ? null : onConfirm,
                    child: Text(l10n.myRefereeingConfirm),
                  ),
                  OutlinedButton(
                    onPressed: busy ? null : onDecline,
                    child: Text(l10n.myRefereeingDecline),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
