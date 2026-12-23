import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import '../../controllers/session_controller.dart';
import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../router/routes.dart';

/// Read-only account information (S16): the email and the user id. The id is selectable so it can
/// be copied. Reads [SessionController.user] and rebuilds when the session changes.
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
            const SizedBox(height: AppSpacing.md),
            Text(
              l10n.profileUserId,
              style: textTheme.labelMedium?.copyWith(color: secondary),
            ),
            SelectableText(user?.id ?? '', style: textTheme.bodyLarge),
            const SizedBox(height: AppSpacing.lg),
            OutlinedButton(
              onPressed: () => context.go(Routes.accountDelete),
              child: Text(l10n.profileDeleteAccount),
            ),
          ],
        );
      },
    );
  }
}
