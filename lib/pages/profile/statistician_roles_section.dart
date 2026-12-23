import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../components/app_error_message.dart';
import '../../components/confirm_dialog.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/statistician_roles_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/staff_link.dart';
import '../../router/routes.dart';

/// "My statistician roles" of the profile (S109): one row per statistician link with "Leave this role".
///
/// Leaving asks first, then removes the link and the role at once (S108). A paused link (its team has no
/// manager) says so. The list loads on the first build of the page and retries on error.
class StatisticianRolesSection extends StatelessWidget {
  const StatisticianRolesSection({super.key, required this.controller});

  final StatisticianRolesController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final body = switch (controller.state) {
          ViewState.idle || ViewState.loading => const Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Center(child: CircularProgressIndicator()),
          ),
          ViewState.error => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                appErrorMessage(context, controller.error!),
                style: TextStyle(color: AppColors.stateWarning(context)),
              ),
              TextButton(
                onPressed: controller.load,
                child: Text(l10n.commonRetry),
              ),
            ],
          ),
          ViewState.ready when controller.links.isEmpty => Text(
            l10n.profileStatisticianRolesEmpty,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          ViewState.ready => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final link in controller.links)
                _StaffLinkRow(
                  key: ValueKey(link.personId),
                  link: link,
                  onLeave: () => _leave(context, link),
                ),
            ],
          ),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.profileStatisticianRoles,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            body,
          ],
        );
      },
    );
  }

  Future<void> _leave(BuildContext context, StaffLink link) async {
    final l10n = AppLocalizations.of(context);
    final left = await showConfirmDialog(
      context,
      title: l10n.staffLinkLeave,
      message: l10n.staffLinkLeaveConfirm(link.teamName),
      confirmLabel: l10n.staffLinkLeave,
      destructive: true,
      onConfirm: () => controller.leave(link),
    );
    if (!left || !context.mounted) return;
    const SnackbarService().showSuccess(
      context,
      l10n.staffLinkLeft(link.teamName),
    );
  }
}

class _StaffLinkRow extends StatelessWidget {
  const _StaffLinkRow({super.key, required this.link, required this.onLeave});

  final StaffLink link;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(link.teamName, style: theme.textTheme.titleSmall),
            if (!link.isActive)
              Text(
                l10n.staffLinkPaused,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                // The statistics of an active team are open to its statisticians (S112).
                if (link.isActive)
                  TextButton(
                    onPressed: () => context.go(
                      Routes.teamStatisticsPath(link.teamProfileId),
                    ),
                    child: Text(l10n.statsAccessTitle),
                  ),
                TextButton(
                  onPressed: onLeave,
                  child: Text(l10n.staffLinkLeave),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
