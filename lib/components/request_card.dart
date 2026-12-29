import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// A request waiting for an answer (S98, S141): the text first, then the actions in a row that wraps
/// on a narrow screen. The card takes the full width of its parent (give the parent a stretch
/// cross-axis); it never shrinks to its text, so it lines up with the other cards of a page.
class RequestCard extends StatelessWidget {
  const RequestCard({super.key, required this.text, required this.actions});

  /// The request text (a plain text or a column with a title and a line).
  final Widget text;

  /// The answer buttons, in reading order.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            text,
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: actions,
            ),
          ],
        ),
      ),
    );
  }
}
