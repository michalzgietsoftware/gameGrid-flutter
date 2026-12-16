import 'package:flutter/material.dart';

import '../../design/tokens.dart';

/// Scrollable body of a league tab (S51). Inside the page's `NestedScrollView` the tab content
/// starts below the pinned tab bar: the first sliver is a [SliverOverlapInjector] that takes the
/// overlap from the absorber in the page header. Outside a `NestedScrollView` (tests that pump a
/// tab alone) there is no absorber and the injector is left out. Right after the injector comes a
/// gap of [AppSpacing.md] (S131), on every tab, so the content never touches the tab bar.
///
/// [slivers] are the tab's own slivers; [onRefresh] wraps the scroll view in a RefreshIndicator.
/// The scroll view always scrolls, so pull to refresh works on short content too.
class TabScrollView extends StatelessWidget {
  const TabScrollView({super.key, required this.slivers, this.onRefresh});

  final List<Widget> slivers;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        ?_overlapInjector(context),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),
        ...slivers,
      ],
    );
    final refresh = onRefresh;
    if (refresh == null) return scroll;
    return RefreshIndicator(onRefresh: refresh, child: scroll);
  }

  static SliverOverlapInjector? _overlapInjector(BuildContext context) {
    if (context.findAncestorStateOfType<NestedScrollViewState>() == null) {
      return null;
    }
    return SliverOverlapInjector(
      handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
    );
  }
}
