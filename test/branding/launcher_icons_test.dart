import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// Header fields of a PNG file, read from the IHDR chunk (PNG spec: bytes 16-25).
typedef PngHeader = ({int width, int height, int colorType});

/// PNG signature (8 bytes) followed by the IHDR chunk: length (4), type (4), then
/// width (4), height (4), bit depth (1), colour type (1). Integers are big-endian.
PngHeader readPngHeader(String path) {
  final bytes = File(path).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  const signature = [137, 80, 78, 71, 13, 10, 26, 10];
  for (var i = 0; i < signature.length; i++) {
    expect(bytes[i], signature[i], reason: '$path is not a PNG file');
  }
  expect(
    String.fromCharCodes(bytes.sublist(12, 16)),
    'IHDR',
    reason: '$path has no IHDR',
  );
  return (
    width: data.getUint32(16),
    height: data.getUint32(20),
    colorType: bytes[25],
  );
}

/// PNG colour types 4 (grey + alpha) and 6 (RGBA) carry an alpha channel.
const _colorTypesWithAlpha = {4, 6};

void main() {
  group('web icons (flutter_launcher_icons, S77)', () {
    test('favicon is 16x16', () {
      final header = readPngHeader('web/favicon.png');
      expect(header.width, 16);
      expect(header.height, 16);
    });

    test('PWA icons match their manifest sizes', () {
      const expected = {
        'web/icons/Icon-192.png': 192,
        'web/icons/Icon-512.png': 512,
        'web/icons/Icon-maskable-192.png': 192,
        'web/icons/Icon-maskable-512.png': 512,
      };
      expected.forEach((path, size) {
        final header = readPngHeader(path);
        expect(header.width, size, reason: path);
        expect(header.height, size, reason: path);
      });
    });
  });

  group('iOS marketing icon (S77)', () {
    const path =
        'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png';

    test('is 1024x1024', () {
      final header = readPngHeader(path);
      expect(header.width, 1024);
      expect(header.height, 1024);
    });

    test('has no alpha channel (App Store requirement)', () {
      final header = readPngHeader(path);
      expect(
        _colorTypesWithAlpha.contains(header.colorType),
        isFalse,
        reason: 'colour type ${header.colorType} carries alpha',
      );
    });
  });
}
