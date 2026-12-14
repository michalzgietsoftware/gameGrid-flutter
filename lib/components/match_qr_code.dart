import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../design/tokens.dart';
import '../domain/qr_png.dart';

/// QR code of a match page (S86 referee, S88 spectator): 200 px, quiet zone 2 modules, error
/// correction M. Dark modules on a white square in every theme, so the code stays scannable in
/// dark mode. The optional [caption] sits under the code at the code's width and wraps with the
/// text scale.
class MatchQrCode extends StatelessWidget {
  const MatchQrCode({
    super.key,
    required this.data,
    required this.semanticsLabel,
    this.caption,
  });

  /// The payload string (see `matchQrPayloadV2`, `matchPublicUrl`).
  final String data;

  /// Read by screen readers instead of the image.
  final String semanticsLabel;

  /// Visible text under the code; null shows the code alone.
  final String? caption;

  static const double size = 200;
  static const int quietZoneModules = qrQuietZoneModules;

  @override
  Widget build(BuildContext context) {
    final qr = QrCode.fromData(
      data: data,
      errorCorrectLevel: qrErrorCorrectLevel,
    );
    // The padding is in logical pixels: one module is size / (modules + 2 * quiet zone).
    final module = size / (qr.moduleCount + 2 * quietZoneModules);
    final code = QrImageView.withQr(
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
    final caption = this.caption;
    if (caption == null) return code;
    return SizedBox(
      width: size,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          code,
          const SizedBox(height: AppSpacing.sm),
          Text(
            caption,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge,
          ),
        ],
      ),
    );
  }
}
