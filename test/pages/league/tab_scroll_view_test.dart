import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/pinned_tab_bar_delegate.dart';
import 'package:game_grid/design/tokens.dart';
import 'package:game_grid/pages/league/tab_scroll_view.dart';

const _content = Key('first-content');

/// A tab body: one box as the first content, after the gap (S131).
Widget _body() => const TabScrollView(
  slivers: [SliverToBoxAdapter(child: SizedBox(key: _content, height: 40))],
);

void main() {
  testWidgets(
    'a tab pumped alone starts its content AppSpacing.md below its top',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SizedBox.expand(child: _body())),
        ),
      );

      expect(
        tester.getTopLeft(find.byKey(_content)).dy -
            tester.getTopLeft(find.byType(TabScrollView)).dy,
        AppSpacing.md,
      );
    },
  );

  testWidgets(
    'inside a NestedScrollView the first content starts AppSpacing.md below the pinned tab bar',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DefaultTabController(
            length: 2,
            child: Scaffold(
              body: NestedScrollView(
                headerSliverBuilder: (context, innerBoxIsScrolled) => [
                  SliverOverlapAbsorber(
                    handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                      context,
                    ),
                    sliver: SliverPersistentHeader(
                      pinned: true,
                      delegate: PinnedTabBarDelegate(
                        const TabBar(
                          tabs: [
                            Tab(text: 'One'),
                            Tab(text: 'Two'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                body: _body(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The pinned header is the tab bar with its outline; its bottom edge is the frame's bottom.
      final tabBarBottom = tester
          .getBottomLeft(
            find
                .ancestor(
                  of: find.byType(TabBar),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          )
          .dy;
      expect(
        tester.getTopLeft(find.byKey(_content)).dy - tabBarBottom,
        AppSpacing.md,
      );
    },
  );
}
