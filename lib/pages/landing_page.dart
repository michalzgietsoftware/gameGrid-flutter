import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app_dependencies.dart';
import '../components/app_logo.dart';
import '../components/app_scaffold.dart';
import '../design/tokens.dart';
import '../domain/client_origin.dart';
import '../l10n/generated/app_localizations.dart';
import '../router/routes.dart';

/// Logo as the hero mark on the landing page.
const double _heroLogoSize = 96;

/// Landing page at `/` (S17, SCR-LANDING): logo, app title, tagline and two entry buttons.
/// No top bar. Signed-in users never stay here: the auth guard sends them to `/dashboard`.
class LandingPage extends StatelessWidget {
  const LandingPage({super.key, this.deleted = false, this.client});

  /// True after an account deletion (S134, `/?deleted=1`): shows the deletion message.
  final bool deleted;

  /// The client app of the deletion (`?client=`), or null. Adds the sign-out note.
  final ClientOrigin? client;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final flags = Dependencies.of(context).flags;
    return AppScaffold(
      showTopBar: false,
      body: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppLogo(size: _heroLogoSize),
              const SizedBox(height: AppSpacing.lg),
              Text(
                l10n.appTitle,
                style: theme.textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.landingTagline,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (deleted) ...[
                const SizedBox(height: AppSpacing.lg),
                Text(
                  l10n.deleteAccountDone,
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                if (client != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    l10n.deleteAccountDoneClient(client!.brandName),
                    style: theme.textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
              const SizedBox(height: AppSpacing.xl),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  if (flags.registerAccount)
                    FilledButton(
                      onPressed: () => context.go(Routes.register),
                      child: Text(l10n.landingGetStarted),
                    ),
                  OutlinedButton(
                    onPressed: () => context.go(Routes.login),
                    child: Text(l10n.topBarSignIn),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
