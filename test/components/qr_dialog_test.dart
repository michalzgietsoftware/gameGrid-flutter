import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/copy_link_button.dart';
import 'package:game_grid/components/match_qr_code.dart';
import 'package:game_grid/components/qr_actions.dart';
import 'package:game_grid/components/qr_dialog.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';

import '../fakes/fake_file_download_service.dart';
import '../fakes/fake_preferences_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/pump_app.dart';
import '../helpers/test_dependencies.dart';

/// S118 QR dialog: opened from a button, shows the code for the URL with its caption, Download QR and
/// Print QR under it (the same service calls as the row), Close dismisses it, no overflow at 320 dp.
const _url = 'https://gamegrid.example/public/leagues/l1';
const _title = 'QR code of the league page';
const _caption = 'Summer Cup';
const _displayCaption = 'Follow the league';
const _pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];

Future<void> _pump(
  WidgetTester tester,
  FakeFileDownloadService files, {
  Locale locale = const Locale('en'),
  String? copyLinkLabel,
}) {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.7.2', envName: 'local'),
    fileDownload: files,
  );
  return pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showQrDialog(
              context,
              url: _url,
              caption: _caption,
              title: _title,
              fileBaseName: _caption,
              displayCaption: _displayCaption,
              copyLinkLabel: copyLinkLabel,
            ),
            child: const Text('Open'),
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

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledRoboto);

  group('showQrDialog (S118)', () {
    testWidgets('shows the code for the URL, the caption and the actions', (
      tester,
    ) async {
      await _pump(tester, FakeFileDownloadService());
      await _open(tester);

      final code = tester.widget<MatchQrCode>(find.byType(MatchQrCode));
      expect(code.data, _url);
      expect(code.semanticsLabel, _title);
      expect(find.text(_displayCaption), findsOneWidget);
      expect(find.text(_title), findsOneWidget);
      expect(find.byType(QrActions), findsOneWidget);
      expect(find.text('Download QR'), findsOneWidget);
      expect(find.text('Print QR'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
    });

    testWidgets('without copyLinkLabel there is no Copy link button', (
      tester,
    ) async {
      await _pump(tester, FakeFileDownloadService());
      await _open(tester);

      expect(find.byType(CopyLinkButton), findsNothing);
    });

    testWidgets('copyLinkLabel adds Copy link above the code (S166)', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeFileDownloadService(),
        copyLinkLabel: 'Copy link',
      );
      await _open(tester);

      expect(find.byType(CopyLinkButton), findsOneWidget);
      expect(find.text('Copy link'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.byType(CopyLinkButton)).dy,
        lessThan(tester.getTopLeft(find.byType(MatchQrCode)).dy),
      );
    });

    testWidgets('the dialog is at most 480 dp wide on a desktop screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, FakeFileDownloadService());
      await _open(tester);

      expect(
        tester
            .getSize(
              find
                  .descendant(
                    of: find.byType(Dialog),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .width,
        lessThanOrEqualTo(qrDialogMaxWidth),
      );
      expect(qrDialogMaxWidth, 480);
    });

    testWidgets('the code sits above the actions', (tester) async {
      await _pump(tester, FakeFileDownloadService());
      await _open(tester);

      final codeBottom = tester.getRect(find.byType(MatchQrCode)).bottom;
      expect(
        tester.getTopLeft(find.text('Download QR')).dy,
        greaterThan(codeBottom),
      );
    });

    testWidgets('Download QR saves smyle-<league>-qr.png', (tester) async {
      final files = FakeFileDownloadService();
      await _pump(tester, files);
      await _open(tester);

      await tester.tap(find.text('Download QR'));
      await _settle(tester);

      expect(files.saves, hasLength(1));
      final save = files.saves.single;
      expect(save.fileName, 'smyle-summer-cup-qr.png');
      expect(save.mimeType, 'image/png');
      expect(save.bytes.sublist(0, 8), _pngSignature);
      expect(files.prints, isEmpty);
    });

    testWidgets('Print QR hands the PNG, the league name and the URL on', (
      tester,
    ) async {
      final files = FakeFileDownloadService();
      await _pump(tester, files);
      await _open(tester);

      await tester.tap(find.text('Print QR'));
      await _settle(tester);

      expect(files.prints, hasLength(1));
      final print = files.prints.single;
      expect(print.url, _url);
      expect(print.title, _caption);
      expect(print.png.sublist(0, 8), _pngSignature);
      expect(files.saves, isEmpty);
    });

    testWidgets('the dialog route is named by its title for screen readers', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, FakeFileDownloadService());
      await _open(tester);

      final route = find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.scopesRoute == true &&
            w.properties.label == _title,
      );
      expect(route, findsOneWidget);
      expect(
        tester.getSemantics(route),
        matchesSemantics(label: _title, scopesRoute: true, namesRoute: true),
      );
      semantics.dispose();
    });

    testWidgets('no actions when the platform cannot save or print', (
      tester,
    ) async {
      await _pump(tester, FakeFileDownloadService(isSupported: false));
      await _open(tester);

      expect(find.byType(MatchQrCode), findsOneWidget);
      expect(find.text('Download QR'), findsNothing);
      expect(find.text('Print QR'), findsNothing);
    });

    testWidgets('Close dismisses the dialog', (tester) async {
      await _pump(tester, FakeFileDownloadService());
      await _open(tester);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(find.byType(MatchQrCode), findsNothing);
      expect(find.text('Open'), findsOneWidget);
    });

    for (final locale in const [Locale('en'), Locale('pl')]) {
      testWidgets(
        'no overflow at 320 dp, text scale 2 (${locale.languageCode})',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          await _pump(tester, FakeFileDownloadService(), locale: locale);
          await _open(tester);

          expect(tester.takeException(), isNull);
          expect(find.byType(MatchQrCode), findsOneWidget);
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
