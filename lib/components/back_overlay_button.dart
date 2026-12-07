import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';

/// Opacity of the surface behind the button: semi-opaque, so the arrow stays readable over any
/// page backdrop, painted or flat.
const double _backgroundOpacity = 0.85;

/// Distance of the button from the top and left edges of the viewport's content band.
const double backButtonInset = AppSpacing.sm;

/// Side of the button: the 48 dp minimum tap target of [IconButton].
const double backButtonExtent = 48;

/// Right edge of the button, measured from the viewport's left edge.
const double backButtonRight = backButtonInset + backButtonExtent;

/// Top inset that keeps the body clear of the button, used only where the body's left edge is
/// inside the button's column (narrow viewports). The button's bottom plus one [AppSpacing.sm] gap.
const double backButtonClearance = backButtonRight + AppSpacing.sm;

/// Back button over the top-left corner of the page content (S17 backtrack 15, owner feedback
/// 2026-12-07). Shown by `AppScaffold` only when a page sets `backPath`, and placed in a Stack
/// above the body so it does not change the body's layout. Pages open with `context.go`, so the
/// button goes to [path] instead of popping a route.
///
/// The button is a normal focusable, labelled [IconButton] (48 dp target).
class BackOverlayButton extends StatelessWidget {
  const BackOverlayButton({super.key, required this.path});

  /// The in-app location the button opens.
  final String path;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface
          .withValues(alpha: _backgroundOpacity),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        icon: const Icon(Icons.arrow_back),
        tooltip: AppLocalizations.of(context).backButtonTooltip,
        onPressed: () => context.go(path),
      ),
    );
  }
}
