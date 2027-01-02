import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/app_tonal_button.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/design/tokens.dart';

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
    for (final withIcon in [false, true]) {
      testWidgets(
        'tonal button is accentFill, not gold, in ${mode.name} (icon: $withIcon)',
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
                  return AppTonalButton(
                    onPressed: () {},
                    icon: withIcon ? const Icon(Icons.link) : null,
                    label: const Text('Tonal'),
                  );
                },
              ),
            ),
          );
          expect(_fill(tester), AppColors.accentFill(ctx));
          expect(_fill(tester), isNot(AppColors.gold));
          expect(find.byIcon(Icons.link).evaluate().isNotEmpty, withIcon);
        },
      );
    }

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
                return const AppTonalButton(
                  onPressed: null,
                  label: Text('Tonal'),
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

  testWidgets('minimumSize is applied', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Center(
            child: AppTonalButton(
              onPressed: null,
              label: Text('T'),
              minimumSize: Size(0, 48),
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(FilledButton)).height, 48);
  });
}
