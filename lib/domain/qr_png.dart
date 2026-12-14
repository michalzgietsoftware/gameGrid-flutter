/// Renders a QR payload with a caption to PNG bytes (S116, download and print of the QR codes).
///
/// The only file in `lib/domain/` that uses Flutter: it draws with `dart:ui` (PictureRecorder, Image,
/// PNG encoding), lays out the caption with `TextPainter` (flutter/painting) and paints the modules
/// with `QrPainter` from qr_flutter. Black and white come from `AppPaletteFixed` (the one place for
/// hex values; print colours do not follow the theme). No widget, no `BuildContext`, no I/O. Keep
/// Flutter imports out of every other file in this folder.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../design/palette.dart';

/// Error correction of every GameGrid QR code (level M, same as `MatchQrCode`).
const int qrErrorCorrectLevel = QrErrorCorrectLevel.M;

/// Quiet zone around the modules, in modules (same as `MatchQrCode`).
const int qrQuietZoneModules = 2;

/// Default width of the PNG in pixels (the spec's 1024 px image).
const int qrPngDefaultPixelSize = 1024;

/// Renders [data] as a QR code with [caption] centred under it and returns PNG bytes.
///
/// The image is [pixelSize] pixels wide; its height is the square code plus the caption block. White
/// background, black modules, error correction M and a quiet zone of [qrQuietZoneModules] modules. The
/// caption is wrapped to the image width; its font shrinks (in steps, down to a floor) when it would
/// take more than two lines, so a long league name stays readable.
Future<Uint8List> renderQrPng({
  required String data,
  required String caption,
  int pixelSize = qrPngDefaultPixelSize,
}) async {
  final qr = QrCode.fromData(
    data: data,
    errorCorrectLevel: qrErrorCorrectLevel,
  );
  final side = pixelSize.toDouble();
  final moduleSize = side / (qr.moduleCount + 2 * qrQuietZoneModules);
  final quietZone = moduleSize * qrQuietZoneModules;
  final codeBottom = quietZone + qr.moduleCount * moduleSize + quietZone;
  final caption0 = _layoutCaption(caption, side);
  final gap = side * 0.03;
  final margin = side * 0.02;
  final captionHeight = caption0 == null ? 0.0 : caption0.height;
  final width = pixelSize;
  final height =
      (codeBottom + (caption0 == null ? 0.0 : gap + captionHeight + margin))
          .ceil();

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final background = ui.Paint()..color = AppPaletteFixed.white;
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    background,
  );

  // The modules are painted into a square of moduleCount modules, placed after the quiet zone.
  canvas.save();
  canvas.translate(quietZone, quietZone);
  final painter = QrPainter.withQr(
    qr: qr,
    eyeStyle: const QrEyeStyle(
      eyeShape: QrEyeShape.square,
      color: AppPaletteFixed.black,
    ),
    dataModuleStyle: const QrDataModuleStyle(
      dataModuleShape: QrDataModuleShape.square,
      color: AppPaletteFixed.black,
    ),
  );
  painter.paint(
    canvas,
    ui.Size(qr.moduleCount * moduleSize, qr.moduleCount * moduleSize),
  );
  canvas.restore();

  if (caption0 != null) {
    caption0.painter.paint(
      canvas,
      ui.Offset((side - caption0.width) / 2, codeBottom + gap),
    );
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) {
      throw StateError('PNG encoding returned no data');
    }
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  } finally {
    image.dispose();
    picture.dispose();
  }
}

/// A laid-out caption: its painter, the measured block [width] and [height].
class _Caption {
  _Caption(this.painter, this.width, this.height);

  final TextPainter painter;
  final double width;
  final double height;
}

/// Font sizes tried in order, as a fraction of the image width. The first one that fits in two lines
/// wins; the last one is used when none does.
const List<double> _captionFontSteps = [0.05, 0.045, 0.04, 0.035, 0.03];

/// Maximum number of caption lines before the font shrinks.
const int _captionMaxLines = 2;

/// Caption width as a fraction of the image width (the rest is the side margin).
const double _captionWidthFraction = 0.9;

/// Lays out [caption] for an image [side] pixels wide. Null for an empty caption.
_Caption? _layoutCaption(String caption, double side) {
  final text = caption.trim();
  if (text.isEmpty) return null;
  final maxWidth = side * _captionWidthFraction;
  TextPainter? painter;
  for (final step in _captionFontSteps) {
    painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: AppPaletteFixed.black,
          fontSize: side * step,
          fontWeight: FontWeight.w600,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    if (painter.computeLineMetrics().length <= _captionMaxLines) break;
  }
  final laid = painter!;
  // The text box is the full wrap width; the painted line may be narrower, so use the longest line.
  final width = laid.computeLineMetrics().fold<double>(
    0,
    (widest, line) => line.width > widest ? line.width : widest,
  );
  return _Caption(laid, width.clamp(0.0, maxWidth), laid.height);
}

/// Browser file name for a league or match PNG: `gamegrid-<kebab-name>-qr.png`.
///
/// [name] is lowercased, the Polish letters are folded to ASCII (ą a, ć c, ę e, ł l, ń n, ó o, ś s,
/// ź z, ż z), every other run of non-alphanumeric characters becomes one dash, and leading and
/// trailing dashes are removed. An empty result falls back to `league`.
String qrFileName(String name) {
  const folds = {
    'ą': 'a',
    'ć': 'c',
    'ę': 'e',
    'ł': 'l',
    'ń': 'n',
    'ó': 'o',
    'ś': 's',
    'ź': 'z',
    'ż': 'z',
  };
  final lower = name.toLowerCase();
  final folded = lower.split('').map((c) => folds[c] ?? c).join();
  final kebab = folded
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return 'gamegrid-${kebab.isEmpty ? 'league' : kebab}-qr.png';
}
