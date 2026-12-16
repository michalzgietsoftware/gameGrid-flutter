import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';

/// Not-found state (S21). Same text for an unknown id and for another user's league (no existence hint).
class LeagueNotFoundView extends StatelessWidget {
  const LeagueNotFoundView({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: AppLayout.feedbackIconSize,
              color: scheme.error,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              l10n.leagueNotFound,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: () => context.go(Routes.dashboard),
              child: Text(l10n.leagueBackToDashboard),
            ),
          ],
        ),
      ),
    );
  }
}
