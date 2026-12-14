import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../components/app_scaffold.dart';
import '../components/page_heading.dart';
import '../components/test_id.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';
import '../router/routes.dart';

/// Shown for any path that is not in the route table.
class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppScaffold(
      title: l10n.notFoundTitle,
      showTopBar: false,
      body: TestId(
        'not-found',
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PageHeading(l10n.notFoundTitle),
              const SizedBox(height: AppSpacing.md),
              Text(
                l10n.notFoundBody,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              TextButton(
                onPressed: () => context.go(Routes.landing),
                child: Text(l10n.notFoundGoHome),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
