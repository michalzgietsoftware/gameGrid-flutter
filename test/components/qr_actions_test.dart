import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/match_qr_code.dart';
import 'package:game_grid/components/qr_actions.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';

import '../fakes/fake_file_download_service.dart';
import '../fakes/fake_preferences_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/pump_app.dart';
import '../helpers/test_dependencies.dart';

/// S116 QrActions (labels S118): hidden without a file service, download saves the PNG under the kebab name, print
/// hands the PNG, caption and URL to the print layout, failures show the snackbars, no overflow at 320 dp.
const _url = 'https://gamegrid.example/public/leagues/l1';
const _caption = 'Summer Cup';
const _pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];

FakeFileDownloadService _files({
  bool supported = true,
  bool saveResult = true,
  bool printResult = true,
}) => FakeFileDownloadService(
  isSupported: supported,
  saveResult: saveResult,
  printResult: printResult,
);

Future<void> _pump(
  WidgetTester tester,
  FakeFileDownloadService files, {
  Locale locale = const Locale('en'),
  double? width,
  List<Widget> leading = const [],
}) {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.7.1', envName: 'local'),
    fileDownload: files,
  );
  return pumpApp(
    tester,
    Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          child: QrActions(
            url: _url,
            caption: _caption,
            fileBaseName: _caption,
            leading: leading,
          ),
        ),
      ),
    ),
    deps: deps,
    locale: locale,
  );
}

/// Lets the real PNG rendering (dart:ui) finish, then rebuilds the tree.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

void main() {
  setUpAll(loadBundledRoboto);

  group('QrActions (S116)', () {
    testWidgets('builds nothing when the platform cannot save or print', (
      tester,
    ) async {
      await _pump(tester, _files(supported: false));

      expect(find.byType(QrActions), findsOneWidget);
      expect(find.text('Download QR'), findsNothing);
      expect(find.text('Print QR'), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets(
      'keeps its leading widgets when the platform cannot save or print',
      (tester) async {
        await _pump(
          tester,
          _files(supported: false),
          leading: const [Text('Lead')],
        );

        expect(find.text('Lead'), findsOneWidget);
        expect(find.text('Download QR'), findsNothing);
        expect(find.text('Print QR'), findsNothing);
      },
    );

    testWidgets('leading widgets come before Download and Print', (
      tester,
    ) async {
      await _pump(tester, _files(), leading: const [Text('Lead')]);

      expect(find.text('Lead'), findsOneWidget);
      expect(find.text('Download QR'), findsOneWidget);
      expect(find.text('Print QR'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Lead')).dx,
        lessThan(tester.getTopLeft(find.text('Download QR')).dx),
      );
    });

    testWidgets('download saves a PNG named smyle-<kebab>-qr.png', (
      tester,
    ) async {
      final files = _files();
      await _pump(tester, files);

      await tester.tap(find.text('Download QR'));
      await _settle(tester);

      expect(files.saves, hasLength(1));
      final save = files.saves.single;
      expect(save.fileName, 'smyle-summer-cup-qr.png');
      expect(save.mimeType, 'image/png');
      expect(save.bytes.sublist(0, 8), _pngSignature);
      expect(files.prints, isEmpty);
      expect(find.text('Could not save the file.'), findsNothing);
    });

    testWidgets(
      'print hands the PNG, the caption and the URL to the print layout',
      (tester) async {
        final files = _files();
        await _pump(tester, files);

        await tester.tap(find.text('Print QR'));
        await _settle(tester);

        expect(files.prints, hasLength(1));
        final print = files.prints.single;
        expect(print.url, _url);
        expect(print.title, _caption);
        expect(print.png.sublist(0, 8), _pngSignature);
        expect(files.saves, isEmpty);
        expect(find.text('Printing is not available here.'), findsNothing);
      },
    );

    testWidgets('a failed download shows the save failure snackbar', (
      tester,
    ) async {
      await _pump(tester, _files(saveResult: false));

      await tester.tap(find.text('Download QR'));
      await _settle(tester);

      expect(find.text('Could not save the file.'), findsOneWidget);
    });

    testWidgets('a failed print shows the print unavailable snackbar', (
      tester,
    ) async {
      await _pump(tester, _files(printResult: false));

      await tester.tap(find.text('Print QR'));
      await _settle(tester);

      expect(find.text('Printing is not available here.'), findsOneWidget);
    });

    testWidgets('a second tap while rendering starts no second action', (
      tester,
    ) async {
      final files = _files();
      await _pump(tester, files);

      await tester.tap(find.text('Download QR'));
      await tester.tap(find.text('Download QR'));
      await _settle(tester);

      expect(files.saves, hasLength(1));
    });

    for (final locale in const [Locale('en'), Locale('pl')]) {
      testWidgets(
        'no overflow in a 200 dp column at 320 dp, text scale 2 (${locale.languageCode})',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          // The real placement: league_share_section.dart and _SpectatorCode give QrActions the width
          // of the QR code (MatchQrCode.size, 200 dp).
          await _pump(
            tester,
            _files(),
            locale: locale,
            width: MatchQrCode.size,
          );

          expect(tester.takeException(), isNull);
          expect(find.byType(QrActions), findsOneWidget);
          expect(
            find.text(
              locale.languageCode == 'pl' ? 'Pobierz QR' : 'Download QR',
            ),
            findsOneWidget,
          );
        },
      );
    }
  });
}
