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
    showSuccessOn(ScaffoldMessenger.of(context), message);
  }

  /// Success message on an already captured [messenger]. The messenger lives under MaterialApp,
  /// so the message stays visible when the page that showed it is replaced (S16 sign-out).
  void showSuccessOn(ScaffoldMessengerState messenger, String message) {
    _show(
      messenger,
      message,
      background: AppColors.success,
      foreground: AppColors.onSuccess,
    );
  }

  /// Error message on an already captured [messenger] (colours from its theme).
  void showErrorOn(ScaffoldMessengerState messenger, String message) {
    final scheme = Theme.of(messenger.context).colorScheme;
    _show(
      messenger,
      message,
      background: scheme.error,
      foreground: scheme.onError,
    );
  }

  void showError(BuildContext context, String message) {
    final scheme = Theme.of(context).colorScheme;
    _show(
      ScaffoldMessenger.of(context),
      message,
      background: scheme.error,
      foreground: scheme.onError,
    );
  }

  void _show(
    ScaffoldMessengerState messenger,
    String message, {
    required Color background,
    required Color foreground,
  }) {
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
