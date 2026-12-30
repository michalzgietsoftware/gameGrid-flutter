import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/design/palette.dart';

/// Expected component defaults per brightness, from the referee app's
/// ref_theme_data.dart / ref_theme_components.dart (c88b4dfc).
class _Expect {
  const _Expect({
    required this.brightness,
    required this.theme,
    required this.background,
    required this.surface,
    required this.border,
    required this.borderStrong,
    required this.primary,
    required this.textPrimary,
    required this.textSecondary,
    required this.accentPrimary,
    required this.accentFill,
    required this.navSelected,
    required this.navSelectedTint,
    required this.stateInactive,
    required this.cardElevation,
  });

  final Brightness brightness;
  final ThemeData Function() theme;
  final Color background;
  final Color surface;
  final Color border;
  final Color borderStrong;
  final Color primary;
  final Color textPrimary;
  final Color textSecondary;
  final Color accentPrimary;
  final Color accentFill;
  final Color navSelected;
  final Color navSelectedTint;
  final Color stateInactive;
  final double cardElevation;
}

final _cases = <String, _Expect>{
  'light': _Expect(
    brightness: Brightness.light,
    theme: AppTheme.light,
    background: AppPaletteLight.background,
    surface: AppPaletteLight.surface,
    border: AppPaletteLight.border,
    borderStrong: AppPaletteLight.borderStrong,
    primary: AppPaletteLight.accentFill,
    textPrimary: AppPaletteLight.textPrimary,
    textSecondary: AppPaletteLight.textSecondary,
    accentPrimary: AppPaletteLight.accentPrimary,
    accentFill: AppPaletteLight.accentFill,
    navSelected: AppPaletteLight.navSelected,
    navSelectedTint: AppPaletteLight.navSelectedTint,
    stateInactive: AppPaletteLight.stateInactive,
    cardElevation: 2,
  ),
  'dark': _Expect(
    brightness: Brightness.dark,
    theme: AppTheme.dark,
    background: AppPaletteDark.background,
    surface: AppPaletteDark.surface,
    border: AppPaletteDark.border,
    borderStrong: AppPaletteDark.borderStrong,
    primary: AppPaletteDark.accentPrimary,
    textPrimary: AppPaletteDark.textPrimary,
    textSecondary: AppPaletteDark.textSecondary,
    accentPrimary: AppPaletteDark.accentPrimary,
    accentFill: AppPaletteDark.accentFill,
    navSelected: AppPaletteDark.navSelected,
    navSelectedTint: AppPaletteDark.navSelectedTint,
    stateInactive: AppPaletteDark.stateInactive,
    cardElevation: 0,
  ),
};

Color? _resolve(WidgetStateProperty<Color?>? property) =>
    property?.resolve(<WidgetState>{});

RoundedRectangleBorder _rounded(ShapeBorder? shape) {
  expect(shape, isA<RoundedRectangleBorder>());
  return shape! as RoundedRectangleBorder;
}

double _radius(ShapeBorder? shape) {
  final radius = _rounded(shape).borderRadius as BorderRadius;
  return radius.topLeft.x;
}

void main() {
  test('light and dark themes build and differ in brightness', () {
    final light = AppTheme.light();
    final dark = AppTheme.dark();

    expect(light.useMaterial3, isTrue);
    expect(dark.useMaterial3, isTrue);
    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(light.colorScheme.primary, isNot(dark.colorScheme.primary));
  });

  for (final entry in _cases.entries) {
    group('${entry.key} theme', () {
      final e = entry.value;
      late final ThemeData theme = e.theme();

      test('brightness, scaffold, scheme and dividers', () {
        expect(theme.brightness, e.brightness);
        expect(theme.colorScheme.brightness, e.brightness);
        expect(theme.scaffoldBackgroundColor, e.background);
        expect(theme.cardColor, e.surface);
        expect(theme.dividerColor, e.border);
        expect(theme.colorScheme.primary, e.primary);
        expect(theme.colorScheme.primaryContainer, e.accentFill);
        // White on primary in both themes, as the referee app sets it.
        expect(theme.colorScheme.onPrimary, AppPaletteFixed.white);
        expect(theme.colorScheme.surface, e.surface);
        expect(theme.colorScheme.onSurface, e.textPrimary);
        expect(theme.colorScheme.error, e.stateInactive);
      });

      test('text theme is bundled Roboto with palette colours', () {
        expect(theme.textTheme.bodyLarge?.fontFamily, 'Roboto');
        expect(theme.textTheme.bodyLarge?.color, e.textPrimary);
        expect(theme.textTheme.bodyMedium?.color, e.textSecondary);
        expect(theme.textTheme.displayLarge?.fontWeight, FontWeight.w300);
        expect(theme.textTheme.labelLarge?.fontWeight, FontWeight.w500);
      });

      test('card: surface, 16 dp radius, 1 dp border, theme elevation', () {
        final card = theme.cardTheme;
        expect(card.color, e.surface);
        expect(card.elevation, e.cardElevation);
        expect(_radius(card.shape), 16);
        expect(_rounded(card.shape).side.color, e.border);
        expect(_rounded(card.shape).side.width, 1);
      });

      test('buttons: gold filled, 1.5 dp outline, 48 dp min height', () {
        final filled = theme.filledButtonTheme.style!;
        expect(_resolve(filled.backgroundColor), AppPaletteFixed.gold);
        expect(_resolve(filled.foregroundColor), AppPaletteFixed.onGold);
        expect(filled.minimumSize?.resolve({})?.height, 48);
        expect(_radius(filled.shape?.resolve({})), 8);

        final outlined = theme.outlinedButtonTheme.style!;
        expect(outlined.side?.resolve({})?.color, e.borderStrong);
        expect(outlined.side?.resolve({})?.width, 1.5);
        expect(_radius(outlined.shape?.resolve({})), 8);

        final text = theme.textButtonTheme.style!;
        expect(_resolve(text.foregroundColor), e.accentPrimary);

        expect(_radius(theme.elevatedButtonTheme.style!.shape?.resolve({})), 8);
      });

      test('chip: pill with gold selected colour and no checkmark', () {
        final chip = theme.chipTheme;
        expect(chip.selectedColor, AppPaletteFixed.gold);
        expect(chip.secondaryLabelStyle!.color, AppPaletteFixed.onGold);
        expect(chip.showCheckmark, isFalse);
        expect(chip.shape, isA<StadiumBorder>());
      });

      testWidgets('selected FilterChip and ChoiceChip render onGold labels', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Material(
              child: Column(
                children: [
                  FilterChip(
                    label: const Text('filter'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                  ChoiceChip(
                    label: const Text('choice'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                  FilterChip(
                    label: const Text('plain'),
                    selected: false,
                    onSelected: (_) {},
                  ),
                ],
              ),
            ),
          ),
        );
        Color? labelColor(String text) => tester
            .widget<RichText>(
              find.descendant(
                of: find.widgetWithText(RawChip, text),
                matching: find.byType(RichText),
              ),
            )
            .text
            .style
            ?.color;
        expect(labelColor('filter'), AppPaletteFixed.onGold);
        expect(labelColor('choice'), AppPaletteFixed.onGold);
        expect(labelColor('plain'), e.textPrimary);
      });

      test('dialog: surface and 16 dp radius', () {
        expect(theme.dialogTheme.backgroundColor, e.surface);
        expect(_radius(theme.dialogTheme.shape), 16);
      });

      test('bottom sheet: 24 dp top radius and a drag handle', () {
        final sheet = theme.bottomSheetTheme;
        expect(sheet.backgroundColor, e.surface);
        expect(sheet.showDragHandle, isTrue);
        final shape = sheet.shape! as RoundedRectangleBorder;
        final radius = shape.borderRadius as BorderRadius;
        expect(radius.topLeft.x, 24);
        expect(radius.bottomLeft, Radius.zero);
      });

      test('list tile: 56 dp minimum height and palette text colour', () {
        expect(theme.listTileTheme.minTileHeight, 56);
        expect(theme.listTileTheme.textColor, e.textPrimary);
      });

      test('input: surface fill, strong border, 2 dp accent focus ring', () {
        final input = theme.inputDecorationTheme;
        expect(input.filled, isTrue);
        expect(input.fillColor, e.surface);
        final enabled = input.enabledBorder! as OutlineInputBorder;
        expect(enabled.borderSide.color, e.borderStrong);
        final focused = input.focusedBorder! as OutlineInputBorder;
        expect(focused.borderSide.width, 2);
        expect(focused.borderSide.color, e.accentPrimary);
      });

      test('navigation bar: 64 dp, selected colours and tint', () {
        final bar = theme.navigationBarTheme;
        expect(bar.height, 64);
        expect(bar.backgroundColor, e.surface);
        expect(bar.indicatorColor, e.navSelectedTint);
        expect(bar.elevation, 0);
        final selectedIcon = bar.iconTheme!.resolve({WidgetState.selected})!;
        expect(selectedIcon.color, e.navSelected);
      });

      test('navigation rail uses the same selected tint, no fill (S131)', () {
        expect(theme.navigationRailTheme.indicatorColor, e.navSelectedTint);
        expect(theme.navigationRailTheme.backgroundColor, Colors.transparent);
      });

      test('app bar: flat, bottom border only', () {
        final bar = theme.appBarTheme;
        expect(bar.backgroundColor, e.surface);
        expect(bar.elevation, 0);
        expect(bar.scrolledUnderElevation, 0);
        expect(bar.centerTitle, isFalse);
      });

      test('snackbar: floating, surface, 8 dp radius', () {
        final snack = theme.snackBarTheme;
        expect(snack.behavior, SnackBarBehavior.floating);
        expect(snack.backgroundColor, e.surface);
        expect(_radius(snack.shape), 8);
      });
    });
  }
}
