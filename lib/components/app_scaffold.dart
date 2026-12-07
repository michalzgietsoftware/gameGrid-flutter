import 'package:flutter/material.dart';

import '../design/backdrop.dart';
import '../design/tokens.dart';
import 'version_footer.dart';

/// Page chrome shared by every screen: app bar, painted backdrop (or the flat
/// page colour with [flat]), safe area, centred content capped at
/// [AppLayout.maxContentWidth] and a [AppSpacing.gutter] side gutter, and the
/// [VersionFooter] line under the body (S81).
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.floatingActionButton,
    this.flat = false,
  });

  /// Already localised by the caller.
  final String title;
  final Widget body;
  final List<Widget> actions;
  final Widget? floatingActionButton;

  /// True for the plain page colour instead of the painted backdrop.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // The painted backdrop must show through the body; flat uses the theme page colour.
      backgroundColor: flat ? null : Colors.transparent,
      appBar: AppBar(title: Text(title), actions: actions),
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
}
