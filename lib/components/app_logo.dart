import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';

/// Bundled brand image (VolleyRef logo, see S73). Also the default team avatar.
const String brandLogoAsset = 'assets/images/volleyref_logo.png';

/// GameGrid brand mark for the top bar, landing page and auth screens.
///
/// Square, [size] logical pixels on each side. Announced with the localised
/// `appLogoSemantics` label.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = AppLayout.logoSize});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      brandLogoAsset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticLabel: AppLocalizations.of(context).appLogoSemantics,
    );
  }
}
