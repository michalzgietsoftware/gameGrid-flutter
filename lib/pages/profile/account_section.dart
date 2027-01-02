import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import '../../controllers/session_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';

/// Account information (S16, S168): the email. The user id is not shown. Reads [SessionController.user]
/// and rebuilds when the session changes. The Delete account entry is [DangerZone], placed last by the page.
class AccountSection extends StatelessWidget {
  const AccountSection({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final secondary = AppColors.textSecondary(context);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final user = session.user;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.profileAccountInfo, style: textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            Text(
              l10n.loginEmail,
              style: textTheme.labelMedium?.copyWith(color: secondary),
            ),
            Text(user?.email ?? '', style: textTheme.bodyLarge),
          ],
        );
      },
    );
  }
}

/// "Danger zone" block (S134, S168): heading and the red Delete account text button to
/// `/account/delete`. The profile page puts it last in the account section, after the referee status.
class DangerZone extends StatelessWidget {
  const DangerZone({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.profileDangerZone,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => context.go(Routes.accountDelete),
            child: Text(l10n.profileDeleteAccount),
          ),
        ),
      ],
    );
  }
}
