import 'package:flutter/material.dart';

import '../../design/tokens.dart';

/// Failure banner above an auth form (S12, S13). Live region, so screen readers announce it.
class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Text(text, style: TextStyle(color: scheme.onErrorContainer)),
      ),
    );
  }
}
