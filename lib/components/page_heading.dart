import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// The page title at the top of a page body (S113). The top bar shows only the brand, so a page
/// whose title used to sit in the bar shows it here instead, once. A header for screen readers.
class PageHeading extends StatelessWidget {
  const PageHeading(this.text, {super.key});

  /// Already localised by the caller.
  final String text;

  @override
  Widget build(BuildContext context) {
    // The top gap keeps the text off the bar's bottom edge at the top of a body.
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Semantics(
        header: true,
        child: Text(text, style: Theme.of(context).textTheme.headlineSmall),
      ),
    );
  }
}
