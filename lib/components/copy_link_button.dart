import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/component_tokens.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';
import 'snackbar_service.dart';
import '../design/tonal_button_style.dart';

/// Tonal button that copies a public [url] to the clipboard (S115).
///
/// Success shows the `linkCopied` snackbar. When the clipboard write fails (browsers that deny
/// clipboard access, plain HTTP, old WebViews) it shows `linkCopyFailed` and a dialog with the URL
/// as selectable text, so the owner can copy it by hand.
///
/// The button keeps the 48 dp minimum tap target. Its text is the accessible label.
class CopyLinkButton extends StatelessWidget {
  const CopyLinkButton({super.key, required this.url, required this.label});

  /// The absolute URL to copy.
  final String url;

  /// Button text, also the accessible name (for example `shareCopyLink`).
  final String label;

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: () => _copy(context),
      icon: const Icon(Icons.link),
      label: Text(label),
      style: tonalButtonStyle(
        context,
        minimumSize: const Size(0, AppComponentTokens.controlMinHeight),
      ),
    );
  }

  Future<void> _copy(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    const snackbars = SnackbarService();
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } on Exception {
      if (!context.mounted) return;
      snackbars.showError(context, l10n.linkCopyFailed);
      await _showFallbackDialog(context);
      return;
    }
    if (!context.mounted) return;
    snackbars.showSuccess(context, l10n.linkCopied);
  }

  Future<void> _showFallbackDialog(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(label),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.linkCopyFailed),
            const SizedBox(height: AppSpacing.sm),
            SelectableText(url),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.commonCancel),
          ),
        ],
      ),
    );
  }
}
