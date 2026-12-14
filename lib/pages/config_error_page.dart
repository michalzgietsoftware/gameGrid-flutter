import 'package:flutter/material.dart';

import '../components/app_scaffold.dart';
import '../components/page_heading.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';

/// Shown instead of the app when the build-time configuration is missing or invalid.
class ConfigErrorPage extends StatelessWidget {
  const ConfigErrorPage({super.key, required this.problems});

  /// Define names reported by `AppConfig.validate()`.
  final List<String> problems;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      title: l10n.appTitle,
      showTopBar: false,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PageHeading(l10n.appTitle),
            const SizedBox(height: AppSpacing.md),
            Text(l10n.placeholderNotConfigured, textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.md),
            for (final name in problems)
              Text(
                name,
                style: Theme.of(context).textTheme.titleSmall,
                textAlign: TextAlign.center,
              ),
          ],
        ),
      ),
    );
  }
}
