import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';
import 'copy_link_button.dart';
import 'match_qr_code.dart';
import 'qr_actions.dart';

/// Widest the QR dialog grows on a desktop screen (S166).
const double qrDialogMaxWidth = 480;

/// Opens the QR dialog of a public league (S118): a modal with [title], the [url] as a
/// [MatchQrCode] (caption [displayCaption] under it), Download QR and Print QR ([QrActions]) under the
/// code, and a Close button.
///
/// [copyLinkLabel] (S166) adds a Copy link button above the code; null leaves it out (the referee
/// code never gets one). The dialog is at most [qrDialogMaxWidth] wide.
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
  String? copyLinkLabel,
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
          constraints: const BoxConstraints(
            minWidth: 280,
            maxWidth: qrDialogMaxWidth,
          ),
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
                        if (copyLinkLabel != null) ...[
                          CopyLinkButton(url: url, label: copyLinkLabel),
                          const SizedBox(height: AppSpacing.md),
                        ],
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
