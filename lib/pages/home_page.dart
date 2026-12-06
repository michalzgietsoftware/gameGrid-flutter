import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';

/// Placeholder landing page; replaced by real screens as specs land.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.supabaseConfigured});

  final bool supabaseConfigured;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.placeholderWelcome,
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              if (!supabaseConfigured) ...[
                const SizedBox(height: 16),
                Text(
                  l10n.placeholderNotConfigured,
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
