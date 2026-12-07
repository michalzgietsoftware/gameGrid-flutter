import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';
import 'app_logo.dart';

/// Circular team avatar: the team's logo URL, or the default brand image when the URL is
/// null, empty or fails to load (for example when logo upload, S29, is still deferred).
class TeamAvatar extends StatelessWidget {
  const TeamAvatar({super.key, this.logoUrl, required this.size});

  /// Optional `teams.logo_url`. Null or blank means "no logo".
  final String? logoUrl;

  /// Edge length of the circle in logical pixels.
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = logoUrl?.trim();
    final semanticLabel = AppLocalizations.of(context).teamAvatarSemantics;
    final Widget image = (url == null || url.isEmpty)
        ? _defaultImage(semanticLabel)
        : Image.network(
            url,
            width: size,
            height: size,
            fit: BoxFit.cover,
            semanticLabel: semanticLabel,
            errorBuilder: (context, error, stackTrace) =>
                _defaultImage(semanticLabel),
          );
    return ClipOval(
      child: SizedBox(width: size, height: size, child: image),
    );
  }

  Widget _defaultImage(String semanticLabel) {
    return Image.asset(
      brandLogoAsset,
      width: size,
      height: size,
      fit: BoxFit.cover,
      semanticLabel: semanticLabel,
    );
  }
}
