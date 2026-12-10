import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../domain/app_error.dart';
import '../l10n/generated/app_localizations.dart';
import 'app_error_message.dart';

/// Error state of a screen or section: localised message for [error] and an optional retry.
///
/// Pass [onRetry] to show the Retry button; omit it when retrying makes no sense.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});

  final AppError error;

  /// Null hides the retry button.
  final VoidCallback? onRetry;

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
              appErrorMessage(context, error),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.md),
              FilledButton(onPressed: onRetry, child: Text(l10n.commonRetry)),
            ],
          ],
        ),
      ),
    );
  }
}
