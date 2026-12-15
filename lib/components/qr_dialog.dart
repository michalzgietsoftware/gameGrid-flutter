import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';
import 'match_qr_code.dart';
import 'qr_actions.dart';

/// Opens the QR dialog of a public league (S118): a modal with [title], the [url] as a
/// [MatchQrCode] (caption [displayCaption] under it), Download QR and Print QR ([QrActions]) under the
/// code, and a Close button.
///
/// [caption] and [fileBaseName] (the league name) feed the PNG and the print layout, as on the match
/// page. The content scrolls when the screen is short. It is a plain [Dialog], not an [AlertDialog]:
/// the QR image lays out with a LayoutBuilder, which an AlertDialog cannot measure intrinsically.
Future<void> showQrDialog(
  BuildContext context, {
  required String url,
  required String caption,
  required String title,
  required String fileBaseName,
  String? displayCaption,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final l10n = AppLocalizations.of(dialogContext);
      // Names the dialog route for screen readers: a plain Dialog has no semanticLabel.
      return Semantics(
        scopesRoute: true,
        namesRoute: true,
        label: title,
        explicitChildNodes: true,
        child: Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.lg,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(dialogContext).textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MatchQrCode(
                          data: url,
                          semanticsLabel: title,
                          caption: displayCaption,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        QrActions(
                          url: url,
                          caption: caption,
                          fileBaseName: fileBaseName,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(l10n.qrClose),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
