import 'package:flutter/material.dart';

import '../../components/app_error_message.dart';
import '../../components/snackbar_service.dart';
import '../../controllers/base_controller.dart';
import '../../controllers/my_statistics_grants_controller.dart';
import '../../design/tokens.dart';
import '../../domain/result.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../models/statistics_grant.dart';
import '../teams/statistics_access_section.dart';

/// "Statistics I can read" of the profile (S112): one card per grant of the signed-in user, with the team,
/// the scope and "Remove" (the grantee may revoke their own grant, S110). A failed remove shows its
/// message in a snackbar and keeps the card. The list loads on the first build and retries on error.
class StatisticsGrantsSection extends StatelessWidget {
  const StatisticsGrantsSection({super.key, required this.controller});

  final MyStatisticsGrantsController controller;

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
          ViewState.ready when controller.grants.isEmpty => Text(
            l10n.profileStatsICanReadEmpty,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          ViewState.ready => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final grant in controller.grants)
                _GrantCard(
                  key: ValueKey(grant.id),
                  grant: grant,
                  onRemove: () => _remove(context, grant),
                ),
            ],
          ),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.profileStatsICanRead,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            body,
          ],
        );
      },
    );
  }

  Future<void> _remove(BuildContext context, MyStatisticsGrant grant) async {
    final result = await controller.remove(grant);
    if (result is Err<void> && context.mounted) {
      const SnackbarService().showError(
        context,
        appErrorMessage(context, result.error),
      );
    }
  }
}

class _GrantCard extends StatelessWidget {
  const _GrantCard({super.key, required this.grant, required this.onRemove});

  final MyStatisticsGrant grant;
  final VoidCallback onRemove;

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
            Text(grant.teamName, style: theme.textTheme.titleSmall),
            Text(
              statsScopeText(
                l10n,
                matchId: grant.matchId,
                matchLabel: grant.matchLabel,
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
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
