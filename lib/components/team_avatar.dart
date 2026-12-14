import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';
import 'app_logo.dart';

/// Circular team avatar: the team's logo URL, or the default brand image when the URL is
/// null, empty or fails to load (for example when logo upload, S29, is still deferred).
///
/// Exposes exactly one semantics node in every state: the label sits on the outer [Semantics]
/// and the images beneath it are excluded from semantics.
///
/// On web the logo uses [WebHtmlElementStrategy.fallback]: hosts without a CORS header block
/// Flutter's XHR fetch, so the browser retries through a plain `<img>` element instead.
class TeamAvatar extends StatelessWidget {
  const TeamAvatar({super.key, this.logoUrl, required this.size});

  /// Optional `teams.logo_url`. Null or blank means "no logo".
  final String? logoUrl;

  /// Edge length of the circle in logical pixels.
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = logoUrl?.trim();
    final Widget image = (url == null || url.isEmpty)
        ? _defaultImage()
        : Image.network(
            url,
            width: size,
            height: size,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
            errorBuilder: (context, error, stackTrace) => _defaultImage(),
          );
    return Semantics(
      label: AppLocalizations.of(context).teamAvatarSemantics,
      image: true,
      child: ClipOval(
        child: SizedBox(width: size, height: size, child: image),
      ),
    );
  }

  Widget _defaultImage() {
    return Image.asset(
      brandLogoAsset,
      width: size,
      height: size,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    );
  }
}
