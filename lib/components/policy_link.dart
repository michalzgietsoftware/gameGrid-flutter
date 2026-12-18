import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';
import '../router/routes.dart';

/// Text link to the GameGrid privacy policy (S101): `/policies/gamegrid` in English,
/// `/policies/gamegrid/pl` in Polish, by the active locale.
///
/// The policy is a static page served by Netlify; on the web the dev-only route
/// (`PolicyRedirectPage`) forwards to the file, so the link opens it in production and in
/// `flutter run`. Off the web the route shows the 404 page (no url launcher in the app yet).
class PolicyLink extends StatelessWidget {
  const PolicyLink({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isPolish = Localizations.localeOf(context).languageCode == 'pl';
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.textPrimary(context),
      ),
      onPressed: () => context.go(
        isPolish ? Routes.policyGamegridPl : Routes.policyGamegrid,
      ),
      child: Text(
        l10n.privacyPolicyLink,
        style: const TextStyle(decoration: TextDecoration.underline),
      ),
    );
  }
}
