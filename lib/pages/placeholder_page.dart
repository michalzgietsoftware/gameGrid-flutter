import 'package:flutter/material.dart';

import '../components/app_scaffold.dart';
import '../components/page_heading.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';

/// Stand-in for a route whose screen is not built yet. Removed as features land.
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({
    super.key,
    required this.routeName,
    this.note,
    this.showTopBar = true,
  });

  /// Route pattern shown as the title (a technical identifier, not copy).
  final String routeName;

  /// Optional technical detail shown under the route name, for example a parsed query value.
  final String? note;

  /// False for the policy pages, which have no top bar (S17).
  final bool showTopBar;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      title: routeName,
      showTopBar: showTopBar,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PageHeading(routeName),
            const SizedBox(height: AppSpacing.md),
            Text(
              l10n.routerPlaceholderBody,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (note != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(note!, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}
