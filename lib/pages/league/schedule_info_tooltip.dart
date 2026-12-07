import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';

/// Info button next to the Generate schedule button (S32): explains the circle method.
///
/// Tapping (or pressing Enter or Space when focused) opens a dialog with the title and body, so the
/// text is reachable without a pointer and is read by screen readers. The tooltip is only a hint
/// on hover and long press; it is not the only way to read the explanation.
class ScheduleInfoTooltip extends StatelessWidget {
  const ScheduleInfoTooltip({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return IconButton(
      tooltip: l10n.scheduleInfoTitle,
      icon: const Icon(Icons.info_outline),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.scheduleInfoTitle),
          content: Text(l10n.scheduleInfoBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                MaterialLocalizations.of(dialogContext).closeButtonLabel,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
