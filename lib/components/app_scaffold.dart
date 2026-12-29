import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/backdrop.dart';
import '../design/tokens.dart';
import '../l10n/generated/app_localizations.dart';
import 'app_top_bar.dart';
import 'back_overlay_button.dart';
import 'version_footer.dart';

/// Page chrome shared by every screen: app bar, painted backdrop (or the flat
/// page colour with [flat]), safe area, centred content capped at
/// [AppLayout.maxContentWidth] and a [AppSpacing.gutter] side gutter, and the
/// [VersionFooter] line under the body (S81).
///
/// The app bar is the [AppTopBar] (S17, S113: the brand only) unless [showTopBar]
/// is false: then a plain AppBar with the [actions] only, and no app bar at all
/// when there are no actions either (landing). [title] never feeds the app bar:
/// it is the browser tab title (after the brand) and the screen reader label of
/// the page; the page body shows its own heading.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    this.title,
    required this.body,
    this.actions = const [],
    this.floatingActionButton,
    this.flat = false,
    this.showTopBar = true,
    this.backPath,
  });

  /// Already localised by the caller. Null means the plain brand as the tab title
  /// and no page label (used while a page loads, so it never shows a placeholder).
  final String? title;
  final Widget body;
  final List<Widget> actions;
  final Widget? floatingActionButton;

  /// True for the plain page colour instead of the painted backdrop.
  final bool flat;

  /// False for pages without the top bar: landing, not found, config error and dev pages.
  final bool showTopBar;

  /// Location of the back button overlaid on the content (S17 backtrack 15). Null means no back
  /// button. Set only by pages that have a parent route (see `Routes.backPathFor`).
  final String? backPath;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final page = title;
    return Title(
      title: page == null ? l10n.appTitle : '${l10n.appTitle} - $page',
      color: Theme.of(context).colorScheme.primary,
      child: Semantics(
        label: page,
        explicitChildNodes: true,
        scopesRoute: true,
        namesRoute: true,
        child: _scaffold(),
      ),
    );
  }

  Widget _scaffold() {
    return Scaffold(
      // The painted backdrop must show through the body; flat uses the theme page colour.
      backgroundColor: flat ? null : Colors.transparent,
      appBar: _appBar(),
      floatingActionButton: floatingActionButton,
      body: AppBackdrop(
        flat: flat,
        child: SafeArea(
          child: Column(
            children: [
              Expanded(child: _content()),
              const VersionFooter(),
            ],
          ),
        ),
      ),
    );
  }

  /// The centred body column, plus the back button over the viewport's top-left corner.
  ///
  /// The button sits in the side margin, left of the column, so it does not change the body's
  /// layout while the column leaves room for it (body left edge at or past
  /// [backButtonRight]). On a narrow viewport the body's left edge is inside the button's column,
  /// so the body gets a [backButtonClearance] top inset: content then starts below the button.
  Widget _content() {
    final back = backPath;
    return LayoutBuilder(
      builder: (context, constraints) {
        final clearance = back == null
            ? 0.0
            : _backClearance(constraints.maxWidth);
        return Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppLayout.maxContentWidth,
                ),
                // Expands the body to the full available height and width.
                child: SizedBox.expand(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppSpacing.gutter,
                      clearance,
                      AppSpacing.gutter,
                      0,
                    ),
                    child: body,
                  ),
                ),
              ),
            ),
            if (back != null)
              Positioned(
                top: backButtonInset,
                left: _backLeft(constraints.maxWidth),
                child: BackOverlayButton(path: back),
              ),
          ],
        );
      },
    );
  }

  /// Top inset of the body for a viewport of [width] dp: [backButtonClearance] when the body's
  /// left edge (the centred column plus the gutter) is inside the button's column, else zero.
  static double _backClearance(double width) {
    final column = math.min(width, AppLayout.maxContentWidth);
    final bodyLeft = (width - column) / 2 + AppSpacing.gutter;
    return bodyLeft < backButtonRight ? backButtonClearance : 0;
  }

  /// Left edge of the back button: just left of the content column when the side margin has room
  /// (S162), else [backButtonInset] from the viewport edge (narrow rule: the body is cleared below).
  static double _backLeft(double width) {
    final column = math.min(width, AppLayout.maxContentWidth);
    final bodyLeft = (width - column) / 2 + AppSpacing.gutter;
    final next = bodyLeft - backButtonExtent - AppSpacing.xs;
    return math.max(backButtonInset, next);
  }

  PreferredSizeWidget? _appBar() {
    if (showTopBar) return AppTopBar(actions: actions);
    if (actions.isEmpty) return null;
    // No implied back button, even on a pushed route: the back button is the content overlay.
    return AppBar(automaticallyImplyLeading: false, actions: actions);
  }
}
