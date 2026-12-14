import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/qr_png.dart';
import 'package:qr_flutter/qr_flutter.dart';

const _pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

/// Decodes [png] and returns the image (the test must run inside `tester.runAsync`).
Future<ui.Image> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final frame = await codec.getNextFrame();
  return frame.image;
}

/// Red, green, blue and alpha of the pixel at ([x], [y]) in an RGBA image.
Future<List<int>> _pixel(ui.Image image, int x, int y) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final offset = (y * image.width + x) * 4;
  return [for (var i = 0; i < 4; i++) data.getUint8(offset + i)];
}

void main() {
  group('renderQrPng', () {
    testWidgets('starts with the PNG signature and is 1024 px wide', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final png = await renderQrPng(
          data: 'https://example.test/matches/m-1',
          caption: 'Summer League',
        );
        expect(png.sublist(0, 8), _pngSignature);
        final image = await _decode(png);
        expect(image.width, 1024);
        // The square code plus a caption block below it.
        expect(image.height, greaterThan(1024));
        image.dispose();
      });
    });

    testWidgets(
      'the code is the module matrix of the payload inside a quiet zone',
      (tester) async {
        await tester.runAsync(() async {
          const data = 'https://example.test/public/leagues/abc';
          final qr = QrCode.fromData(
            data: data,
            errorCorrectLevel: qrErrorCorrectLevel,
          );
          final png = await renderQrPng(data: data, caption: '');
          final image = await _decode(png);
          // No caption: the image is the square code alone.
          expect(image.height, 1024);
          final module = 1024 / (qr.moduleCount + 2 * qrQuietZoneModules);
          // The quiet zone is white.
          expect(await _pixel(image, 1, 1), [255, 255, 255, 255]);
          // The centre of the top-left finder module is black.
          final corner = (qrQuietZoneModules * module + module / 2).floor();
          expect(await _pixel(image, corner, corner), [0, 0, 0, 255]);
          image.dispose();
        });
      },
    );

    testWidgets('equal payloads give equal bytes, different payloads differ', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final a1 = await renderQrPng(
          data: 'https://example.test/matches/a',
          caption: 'League',
        );
        final a2 = await renderQrPng(
          data: 'https://example.test/matches/a',
          caption: 'League',
        );
        final b = await renderQrPng(
          data: 'https://example.test/matches/b',
          caption: 'League',
        );
        expect(a1, a2);
        expect(a1, isNot(b));
      });
    });

    testWidgets('a long caption wraps and the image keeps its width', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final caption = List.filled(12, 'Very long league name').join(' ');
        final png = await renderQrPng(
          data: 'https://example.test/x',
          caption: caption,
        );
        final image = await _decode(png);
        expect(image.width, 1024);
        expect(image.height, greaterThan(1024 + 50));
        image.dispose();
      });
    });

    testWidgets('a custom pixel size sets the width', (tester) async {
      await tester.runAsync(() async {
        final png = await renderQrPng(data: 'x', caption: '', pixelSize: 512);
        final image = await _decode(png);
        expect(image.width, 512);
        expect(image.height, 512);
        image.dispose();
      });
    });
  });

  group('qrFileName', () {
    test('kebab-cases an ASCII name', () {
      expect(
        qrFileName('Summer League 2026'),
        'gamegrid-summer-league-2026-qr.png',
      );
    });

    test('folds Polish letters to ASCII', () {
      expect(
        qrFileName('Liga Łódzka Żółw Ęć Ńś Ąó'),
        'gamegrid-liga-lodzka-zolw-ec-ns-ao-qr.png',
      );
    });

    test('collapses runs of other characters and trims dashes', () {
      expect(
        qrFileName('  --Mecz: A vs. B!!  '),
        'gamegrid-mecz-a-vs-b-qr.png',
      );
    });

    test('falls back to league when nothing is left', () {
      expect(qrFileName(''), 'gamegrid-league-qr.png');
      expect(qrFileName('   '), 'gamegrid-league-qr.png');
      expect(qrFileName('!!!'), 'gamegrid-league-qr.png');
    });
  });
}
