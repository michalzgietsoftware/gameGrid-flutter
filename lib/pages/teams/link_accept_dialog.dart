import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import '../../l10n/generated/app_localizations.dart';

/// Accept confirmation of a league link request (S98), shared by My teams and the dashboard
/// notifications (S141): the request text, and the public-league note when [showNote] is set.
/// Pops true on accept, false or null on cancel.
class LinkAcceptDialog extends StatelessWidget {
  const LinkAcceptDialog({
    super.key,
    required this.text,
    required this.showNote,
  });

  final String text;
  final bool showNote;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text),
          if (showNote) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(l10n.linkRequestAcceptNote),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.linkRequestAccept),
        ),
      ],
    );
  }
}
