import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/design/tokens.dart';
import 'package:game_grid/design/tonal_button_style.dart';

Color _fill(WidgetTester tester) => tester
    .widget<Material>(
      find.descendant(
        of: find.byType(FilledButton),
        matching: find.byType(Material),
      ),
    )
    .color!;

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('tonal button is accentFill, not gold, in ${mode.name}', (
      tester,
    ) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          home: Builder(
            builder: (context) {
              ctx = context;
              return Column(
                children: [
                  FilledButton.tonal(
                    style: tonalButtonStyle(context),
                    onPressed: () {},
                    child: const Text('Tonal'),
                  ),
                ],
              );
            },
          ),
        ),
      );
      expect(_fill(tester), AppColors.accentFill(ctx));
      expect(_fill(tester), isNot(AppColors.gold));
    });

    testWidgets(
      'disabled tonal button is border fill with textTertiary text in ${mode.name}',
      (tester) async {
        late BuildContext ctx;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: mode,
            home: Builder(
              builder: (context) {
                ctx = context;
                return Column(
                  children: [
                    FilledButton.tonal(
                      style: tonalButtonStyle(context),
                      onPressed: null,
                      child: const Text('Tonal'),
                    ),
                  ],
                );
              },
            ),
          ),
        );
        expect(_fill(tester), AppColors.border(ctx));
        expect(
          DefaultTextStyle.of(tester.element(find.text('Tonal'))).style.color,
          AppColors.textTertiary(ctx),
        );
      },
    );
  }
}
