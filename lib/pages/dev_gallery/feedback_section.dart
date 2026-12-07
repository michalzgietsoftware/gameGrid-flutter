// DEV ONLY (S79): part of the dev component gallery. English strings here are exempt from l10n.
import 'package:flutter/material.dart';

import '../../components/confirm_dialog.dart';
import '../../components/empty_view.dart';
import '../../components/error_view.dart';
import '../../components/loading_view.dart';
import '../../components/snackbar_service.dart';
import '../../design/tokens.dart';
import '../../domain/app_error.dart';
import '../../domain/result.dart';
import 'gallery_section.dart';

/// Feedback components: snackbars, loading, error (one per AppError kind), empty and confirm.
class FeedbackSection extends StatelessWidget {
  const FeedbackSection({super.key});

  static const _snackbar = SnackbarService();

  @override
  Widget build(BuildContext context) {
    return GallerySection(
      title: 'Feedback',
      children: [
        const Text('Snackbars (SnackbarService)'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            FilledButton(
              onPressed: () => _snackbar.showSuccess(
                context,
                'Success snackbar (dev gallery)',
              ),
              child: const Text('Success snackbar'),
            ),
            OutlinedButton(
              onPressed: () =>
                  _snackbar.showError(context, 'Error snackbar (dev gallery)'),
              child: const Text('Error snackbar'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        const Text('LoadingView: spinner and skeleton'),
        const SizedBox(height: AppSpacing.xs),
        const SizedBox(height: 80, child: LoadingView()),
        const SizedBox(
          height: 180,
          child: LoadingView(skeleton: true, rowCount: 2),
        ),
        const SizedBox(height: AppSpacing.md),
        const Text('ErrorView: one per AppError kind'),
        const SizedBox(height: AppSpacing.xs),
        for (final error in _errors) ...[
          ErrorView(
            error: error,
            onRetry: () =>
                _snackbar.showSuccess(context, 'Retry pressed (dev gallery)'),
          ),
          const Divider(),
        ],
        const SizedBox(height: AppSpacing.md),
        const Text('EmptyView'),
        const SizedBox(height: AppSpacing.xs),
        EmptyView(
          icon: Icons.inbox_outlined,
          title: 'Nothing here yet',
          body: 'Example body text for the empty state.',
          actionLabel: 'Example action',
          onAction: () =>
              _snackbar.showSuccess(context, 'Action pressed (dev gallery)'),
        ),
        const SizedBox(height: AppSpacing.md),
        const Text('showConfirmDialog'),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            OutlinedButton(
              onPressed: () => _confirm(
                context,
                label: 'Confirm (succeeds)',
                onConfirm: () async => const Ok<void>(null),
              ),
              child: const Text('Confirm succeeds'),
            ),
            OutlinedButton(
              onPressed: () => _confirm(
                context,
                label: 'Confirm (returns Err)',
                onConfirm: () async => const Err<void>(Network()),
              ),
              child: const Text('Confirm returns Err'),
            ),
            OutlinedButton(
              onPressed: () => _confirm(
                context,
                label: 'Confirm (throws)',
                onConfirm: () async {
                  throw StateError('Thrown on purpose by the dev gallery');
                },
              ),
              child: const Text('Confirm throws'),
            ),
            OutlinedButton(
              onPressed: () => _confirm(
                context,
                label: 'Destructive confirm',
                destructive: true,
                onConfirm: () async => const Ok<void>(null),
              ),
              child: const Text('Destructive confirm'),
            ),
          ],
        ),
      ],
    );
  }

  /// One sample of every [AppError] subtype (Conflict shown once, its message is generic).
  static const List<AppError> _errors = [
    Unauthenticated(),
    Forbidden(),
    NotFound(),
    Conflict(ConflictKind.versionMismatch),
    Validation({'name': 'Required'}, null),
    Network(),
    Unknown('dev gallery sample'),
  ];

  Future<void> _confirm(
    BuildContext context, {
    required String label,
    bool destructive = false,
    required Future<Result<void>> Function() onConfirm,
  }) async {
    final confirmed = await showConfirmDialog(
      context,
      title: label,
      message: 'Dev gallery sample dialog.',
      destructive: destructive,
      onConfirm: onConfirm,
    );
    if (!context.mounted) return;
    if (confirmed) {
      _snackbar.showSuccess(context, '$label: confirmed');
    } else {
      _snackbar.showError(context, '$label: cancelled or failed');
    }
  }
}
