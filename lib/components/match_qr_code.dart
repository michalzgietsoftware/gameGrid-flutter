import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Owner-only QR code of a match for the referee app (S44): 200 px, quiet zone 2 modules, error
/// correction M. Dark modules on a white square in every theme, so the code stays scannable in
/// dark mode.
class MatchQrCode extends StatelessWidget {
  const MatchQrCode({
    super.key,
    required this.data,
    required this.semanticsLabel,
  });

  /// The payload string (see `matchQrPayload`).
  final String data;

  /// Read by screen readers instead of the image.
  final String semanticsLabel;

  static const double size = 200;
  static const int quietZoneModules = 2;

  @override
  Widget build(BuildContext context) {
    final qr = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    // The padding is in logical pixels: one module is size / (modules + 2 * quiet zone).
    final module = size / (qr.moduleCount + 2 * quietZoneModules);
    return QrImageView.withQr(
      qr: qr,
      size: size,
      padding: EdgeInsets.all(module * quietZoneModules),
      backgroundColor: Colors.white,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Colors.black,
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Colors.black,
      ),
      semanticsLabel: semanticsLabel,
    );
  }
}
