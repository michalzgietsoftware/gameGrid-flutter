import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Transient success and error messages (replaces the legacy sonner toasts).
///
/// Uses `ScaffoldMessenger.of(context)`, so no GlobalKey is needed. Pages call it;
/// controllers never hold a [BuildContext].
class SnackbarService {
  const SnackbarService();

  /// How long a message stays on screen before it dismisses itself.
  static const Duration displayDuration = Duration(seconds: 4);

  void showSuccess(BuildContext context, String message) {
    _show(
      context,
      message,
      background: AppColors.success,
      foreground: AppColors.onSuccess,
    );
  }

  void showError(BuildContext context, String message) {
    final scheme = Theme.of(context).colorScheme;
    _show(
      context,
      message,
      background: scheme.error,
      foreground: scheme.onError,
    );
  }

  void _show(
    BuildContext context,
    String message, {
    required Color background,
    required Color foreground,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: TextStyle(color: foreground)),
          backgroundColor: background,
          duration: displayDuration,
          showCloseIcon: true,
          closeIconColor: foreground,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
