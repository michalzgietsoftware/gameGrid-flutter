import 'package:flutter/material.dart';

import '../components/app_scaffold.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';

/// Placeholder landing page; replaced by real screens as specs land.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.supabaseConfigured});

  final bool supabaseConfigured;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      title: l10n.appTitle,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.placeholderWelcome,
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            if (!supabaseConfigured) ...[
              const SizedBox(height: AppSpacing.md),
              Text(l10n.placeholderNotConfigured, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}
