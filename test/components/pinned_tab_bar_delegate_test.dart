import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/pinned_tab_bar_delegate.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/design/component_tokens.dart';
import 'package:game_grid/design/tokens.dart';

/// A pinned tab bar in a scroll view, as the league pages build it (S51, S131).
Future<void> _pump(WidgetTester tester, ThemeData theme) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: DefaultTabController(
        length: 2,
        child: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverPersistentHeader(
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
              const SliverToBoxAdapter(child: SizedBox(height: 800)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The decoration that frames the tab bar.
BoxDecoration _frame(WidgetTester tester) {
  final box = tester.widget<DecoratedBox>(
    find
        .ancestor(of: find.byType(TabBar), matching: find.byType(DecoratedBox))
        .first,
  );
  return box.decoration as BoxDecoration;
}

void main() {
  for (final theme in [AppTheme.light(), AppTheme.dark()]) {
    final name = theme.brightness.name;

    testWidgets('$name: the tabs have no fill and a 1 px outline', (
      tester,
    ) async {
      await _pump(tester, theme);

      // Scaffold and Material paint transparent boxes only: no visible fill sits inside the frame.
      expect(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is DecoratedBox),
          matching: find.byWidgetPredicate(
            (w) => w is ColoredBox && w.color.a > 0,
          ),
        ),
        findsNothing,
      );
      final decoration = _frame(tester);
      expect(decoration.color, isNull);
      final border = decoration.border! as Border;
      expect(border.top.width, AppComponentTokens.outlineWidth);
      expect(
        border.top.color,
        AppColors.border(tester.element(find.byType(TabBar))),
      );
      expect(decoration.borderRadius, BorderRadius.circular(AppRadius.md));
    });

    testWidgets('$name: the header keeps the tab bar height plus the outline', (
      tester,
    ) async {
      await _pump(tester, theme);

      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      final header = tester.getSize(
        find
            .ancestor(
              of: find.byType(TabBar),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect(
        header.height,
        tabBar.preferredSize.height + 2 * AppComponentTokens.outlineWidth,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
