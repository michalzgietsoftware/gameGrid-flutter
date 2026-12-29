import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/statistics_access_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/statistics_grant.dart';
import 'statistics_access_dialog.dart';
import '../../design/tonal_button_style.dart';

/// The "Statistics access" section of the team editor (S112).
///
/// Lists the managers and statisticians (rows marked "via role", no remove) and the granted users, each
/// with its scope (all matches or one match). The add and remove controls show only when
/// [StatisticsAccessController.canManage] (the owner and the statisticians); a plain manager reads the list.
/// Names only, never e-mails. A failed remove shows its message in a snackbar and keeps the row.
class StatisticsAccessSection extends StatelessWidget {
  const StatisticsAccessSection({super.key, required this.controller});

  final StatisticsAccessController controller;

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
          ViewState.ready => _ready(context),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.statsAccessTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              l10n.statsAccessExplain,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            body,
          ],
        );
      },
    );
  }

  Widget _ready(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final grants = controller.grants;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final reader in controller.implicitReaders)
          _Row(
            key: ValueKey('reader-${reader.userId}'),
            name: reader.userDisplayName ?? l10n.membersUnnamed,
            detail: l10n.statsAccessViaRole,
          ),
        for (final grant in grants)
          _Row(
            key: ValueKey('grant-${grant.id}'),
            name: grant.userDisplayName ?? l10n.membersUnnamed,
            detail: statsScopeText(
              l10n,
              matchId: grant.matchId,
              matchLabel: grant.matchLabel,
            ),
            onRemove: controller.canManage
                ? () => _remove(context, grant)
                : null,
          ),
        if (grants.isEmpty)
          Text(
            l10n.statsAccessNone,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        if (controller.canManage) ...[
          const SizedBox(height: AppSpacing.md),
          FilledButton.tonal(
            style: tonalButtonStyle(context),
            onPressed: () =>
                showAddStatisticsAccessDialog(context, controller: controller),
            child: Text(l10n.statsAccessAdd),
          ),
        ],
      ],
    );
  }

  Future<void> _remove(BuildContext context, StatisticsGrant grant) async {
    final result = await controller.remove(grant.id);
    if (result is Err<void> && context.mounted) {
      const SnackbarService().showError(
        context,
        appErrorMessage(context, result.error),
      );
    }
  }
}

/// The scope text of a grant (S112): "All matches" without a match, else the match label, or the generic
/// "One match" when the match is not in the list. Shared by the team section and the profile list.
String statsScopeText(
  AppLocalizations l10n, {
  required String? matchId,
  required String? matchLabel,
}) {
  if (matchId == null) return l10n.statsAccessScopeAll;
  return matchLabel ?? l10n.statsAccessScopeMatch;
}

/// One row of the section: a name, its detail line and an optional remove button (48 dp).
class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.name,
    required this.detail,
    this.onRemove,
  });

  final String name;
  final String detail;
  final VoidCallback? onRemove;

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
            Text(name, style: theme.textTheme.titleSmall),
            Text(
              detail,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (onRemove != null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: onRemove,
                  child: Text(l10n.statsAccessRemove),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
