import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/design/backdrop.dart';
import 'package:game_grid/design/backdrop_painter.dart';
import 'package:game_grid/design/palette.dart';

/// Hosts an [AppBackdrop] whose [flat] flag can be flipped at runtime, as the gallery toggle does.
class _Host extends StatefulWidget {
  const _Host({required this.initialFlat});

  final bool initialFlat;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late bool flat = widget.initialFlat;

  void setFlat(bool value) => setState(() => flat = value);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackdrop(
        flat: flat,
        child: const Center(child: _Counter(key: Key('counter'))),
      ),
    );
  }
}

/// Stateful child: its State must survive a flat toggle.
class _Counter extends StatefulWidget {
  const _Counter({super.key});

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => setState(() => taps++),
      child: Text('taps $taps'),
    );
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required Brightness brightness,
  required bool flat,
}) {
  return tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light(),
      home: _Host(initialFlat: flat),
    ),
  );
}

// Matched by painter type and page colour: Material's own ink effects also use CustomPaint and
// ColoredBox, so a plain type finder would count those too.
Finder get _paintedLayer => find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is AppBackdropPainter,
);

Finder get _flatLayer => find.byWidgetPredicate(
  (w) =>
      w is ColoredBox &&
      (w.color == AppPaletteLight.background ||
          w.color == AppPaletteDark.background),
);

void main() {
  for (final brightness in Brightness.values) {
    final label = brightness.name;

    testWidgets('$label: painted mode paints the backdrop, no flat colour', (
      tester,
    ) async {
      await _pump(tester, brightness: brightness, flat: false);

      expect(_paintedLayer, findsOneWidget);
      expect(_flatLayer, findsNothing);
      final painter = tester.widget<CustomPaint>(_paintedLayer).painter;
      expect(painter, isA<AppBackdropPainter>());
    });

    testWidgets('$label: flat mode shows the plain page colour', (
      tester,
    ) async {
      await _pump(tester, brightness: brightness, flat: true);

      expect(_paintedLayer, findsNothing);
      final box = tester.widget<ColoredBox>(_flatLayer);
      final expected = brightness == Brightness.dark
          ? AppPaletteDark.background
          : AppPaletteLight.background;
      expect(box.color, expected);
    });
  }

  testWidgets('toggling flat keeps the child State instance', (tester) async {
    await _pump(tester, brightness: Brightness.light, flat: false);

    await tester.tap(find.byKey(const Key('counter')));
    await tester.pump();
    final before = tester.state<_CounterState>(
      find.byKey(const Key('counter')),
    );
    expect(before.taps, 1);

    final host = tester.state<_HostState>(find.byType(_Host));
    host.setFlat(true);
    await tester.pump();

    expect(_flatLayer, findsOneWidget);
    final after = tester.state<_CounterState>(find.byKey(const Key('counter')));
    expect(identical(before, after), isTrue);
    expect(after.taps, 1);

    host.setFlat(false);
    await tester.pump();
    expect(
      identical(
        before,
        tester.state<_CounterState>(find.byKey(const Key('counter'))),
      ),
      isTrue,
    );
  });

  test('painter repaints only when a colour or opacity changes', () {
    const base = AppBackdropPainter(
      gradientTop: AppPaletteLight.backgroundTop,
      gradientBottom: AppPaletteLight.backgroundBottom,
      shapeColor: AppPaletteLight.backdropShape,
      shapeOpacity: 0.06,
      swooshColor: AppPaletteLight.backdropSwoosh,
      swooshOpacity: 0.22,
      swooshAltColor: AppPaletteLight.backdropSwooshAlt,
      swooshAltOpacity: 0.18,
    );
    const same = AppBackdropPainter(
      gradientTop: AppPaletteLight.backgroundTop,
      gradientBottom: AppPaletteLight.backgroundBottom,
      shapeColor: AppPaletteLight.backdropShape,
      shapeOpacity: 0.06,
      swooshColor: AppPaletteLight.backdropSwoosh,
      swooshOpacity: 0.22,
      swooshAltColor: AppPaletteLight.backdropSwooshAlt,
      swooshAltOpacity: 0.18,
    );
    const changedOpacity = AppBackdropPainter(
      gradientTop: AppPaletteLight.backgroundTop,
      gradientBottom: AppPaletteLight.backgroundBottom,
      shapeColor: AppPaletteLight.backdropShape,
      shapeOpacity: 0.07,
      swooshColor: AppPaletteLight.backdropSwoosh,
      swooshOpacity: 0.22,
      swooshAltColor: AppPaletteLight.backdropSwooshAlt,
      swooshAltOpacity: 0.18,
    );

    expect(base.shouldRepaint(same), isFalse);
    expect(base.shouldRepaint(changedOpacity), isTrue);
  });
}
