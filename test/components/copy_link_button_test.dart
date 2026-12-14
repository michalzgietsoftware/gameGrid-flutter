import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/copy_link_button.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';

import '../fakes/fake_preferences_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/pump_app.dart';
import '../helpers/test_dependencies.dart';

final _deps = fakeDependencies(
  preferences: FakePreferencesService(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.7.1', envName: 'local'),
);

const _url = 'https://gamegrid.example/public/leagues/l1';

/// Routes Clipboard.setData through the test messenger. [onSet] returns the text to record;
/// a thrown error simulates a denied clipboard.
void _mockClipboard(void Function(String text)? onSet, {bool fail = false}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          if (fail) {
            throw PlatformException(
              code: 'denied',
              message: 'clipboard denied',
            );
          }
          onSet?.call((call.arguments as Map)['text'] as String);
          return null;
        }
        return null;
      });
}

void main() {
  setUpAll(loadBundledRoboto);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('copies the URL and shows the linkCopied snackbar', (
    tester,
  ) async {
    String? copied;
    _mockClipboard((text) => copied = text);

    await pumpApp(
      tester,
      const Scaffold(
        body: Center(
          child: CopyLinkButton(url: _url, label: 'Copy link'),
        ),
      ),
      deps: _deps,
    );

    await tester.tap(find.text('Copy link'));
    await tester.pump();

    expect(copied, _url);
    expect(find.text('Link copied'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets(
    'a failing clipboard shows the snackbar and a dialog with the URL',
    (tester) async {
      _mockClipboard(null, fail: true);

      await pumpApp(
        tester,
        const Scaffold(
          body: Center(
            child: CopyLinkButton(url: _url, label: 'Copy link'),
          ),
        ),
        deps: _deps,
      );

      await tester.tap(find.text('Copy link'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(SelectableText, _url),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Could not copy. Select the link below.'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('Could not copy. Select the link below.'),
        findsNWidgets(2),
      );
      expect(find.text('Link copied'), findsNothing);
    },
  );

  testWidgets(
    'no overflow at 320 dp with text scale 2, button and fallback dialog',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      _mockClipboard(null, fail: true);

      const longUrl =
          'https://gamegrid.example.org/app/public/leagues/0f8c2b7e-1d2a-4c3b-9e8f-7a6b5c4d3e2f';
      await pumpApp(
        tester,
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(2),
          ),
          child: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: CopyLinkButton(url: longUrl, label: 'Kopiuj link'),
            ),
          ),
        ),
        deps: _deps,
        locale: const Locale('pl'),
      );

      expect(tester.takeException(), isNull);
      final button = find.byType(FilledButton);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(SelectableText, longUrl), findsOneWidget);
    },
  );
}
