import 'package:flutter/material.dart';

import '../design/component_tokens.dart';
import '../design/tokens.dart';

/// A [TabBar] pinned at the top of a `NestedScrollView` header (S51): the header above it scrolls
/// away on a small screen, so the tab content keeps its height at a large text scale.
class PinnedTabBarDelegate extends SliverPersistentHeaderDelegate {
  const PinnedTabBarDelegate(this.tabBar);

  final TabBar tabBar;

  /// The tab bar plus the outline on both edges (S131: the tabs have no fill).
  @override
  double get minExtent => _extent;

  @override
  double get maxExtent => _extent;

  double get _extent =>
      tabBar.preferredSize.height + 2 * AppComponentTokens.outlineWidth;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    // No fill (S131): the page background shows through the pinned tabs, framed by a 1 px outline.
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(
          color: AppColors.border(context),
          width: AppComponentTokens.outlineWidth,
        ),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppComponentTokens.outlineWidth),
        child: tabBar,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant PinnedTabBarDelegate oldDelegate) =>
      oldDelegate.tabBar != tabBar;
}
