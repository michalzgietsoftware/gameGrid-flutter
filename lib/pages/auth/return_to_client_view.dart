import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import '../../domain/client_origin.dart';
import '../../l10n/generated/app_localizations.dart';

/// The "return to the client app" message of a client-origin flow (S134): a heading and the text
/// that sends the user back to [client] to sign in. The session stays signed in; no navigation.
class ReturnToClientView extends StatelessWidget {
  const ReturnToClientView({super.key, required this.client});

  final ClientOrigin client;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.authReturnToClientTitle, style: textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.authReturnToClientBody(client.brandName),
          style: textTheme.bodyLarge,
        ),
      ],
    );
  }
}
