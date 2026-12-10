import 'package:flutter/material.dart';

/// A [TabBar] pinned at the top of a `NestedScrollView` header (S51): the header above it scrolls
/// away on a small screen, so the tab content keeps its height at a large text scale.
class PinnedTabBarDelegate extends SliverPersistentHeaderDelegate {
  const PinnedTabBarDelegate(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    // Opaque, so the scrolled content does not show through the pinned tabs.
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(covariant PinnedTabBarDelegate oldDelegate) =>
      oldDelegate.tabBar != tabBar;
}
