import 'package:flutter/material.dart';

import '../design/backdrop.dart';
import '../design/tokens.dart';
import 'app_top_bar.dart';
import 'version_footer.dart';

/// Page chrome shared by every screen: app bar, painted backdrop (or the flat
/// page colour with [flat]), safe area, centred content capped at
/// [AppLayout.maxContentWidth] and a [AppSpacing.gutter] side gutter, and the
/// [VersionFooter] line under the body (S81).
///
/// The app bar is the [AppTopBar] (S17) unless [showTopBar] is false: then the
/// plain AppBar with [title] is used, and no app bar at all when there is no
/// title either (landing).
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    this.title,
    required this.body,
    this.actions = const [],
    this.floatingActionButton,
    this.flat = false,
    this.showTopBar = true,
  });

  /// Already localised by the caller. Null means no title text in the app bar.
  final String? title;
  final Widget body;
  final List<Widget> actions;
  final Widget? floatingActionButton;

  /// True for the plain page colour instead of the painted backdrop.
  final bool flat;

  /// False for pages without the top bar: landing, policies, error and dev pages.
  final bool showTopBar;

  @override
  Widget build(BuildContext context) {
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
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppLayout.maxContentWidth,
                    ),
                    // Expands the body to the full available height and width.
                    child: SizedBox.expand(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.gutter,
                        ),
                        child: body,
                      ),
                    ),
                  ),
                ),
              ),
              const VersionFooter(),
            ],
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget? _appBar() {
    if (showTopBar) return AppTopBar(title: title, actions: actions);
    if (title == null && actions.isEmpty) return null;
    return AppBar(title: title == null ? null : Text(title!), actions: actions);
  }
}
