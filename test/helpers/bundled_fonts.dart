import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the bundled Roboto (the app font, see `pubspec.yaml`) into the test engine.
///
/// Without it flutter_test draws text in Ahem, where every glyph is one em wide, so labels are about
/// twice as wide as on a phone and width checks (overflow at 320 dp) fail for no real reason.
/// Call it from `setUpAll` in tests that check widths.
Future<void> loadBundledRoboto() async {
  final loader = FontLoader('Roboto');
  for (final weight in ['Light', 'Regular', 'Medium', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/Roboto-$weight.ttf'));
  }
  await loader.load();
}
