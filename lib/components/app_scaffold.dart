import 'package:flutter/material.dart';

import '../design/tokens.dart';

/// Page chrome shared by every screen: app bar, safe area, centred content
/// capped at [AppLayout.maxContentWidth] and a [AppSpacing.gutter] side gutter.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.floatingActionButton,
  });

  /// Already localised by the caller.
  final String title;
  final Widget body;
  final List<Widget> actions;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      floatingActionButton: floatingActionButton,
      body: SafeArea(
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
    );
  }
}
