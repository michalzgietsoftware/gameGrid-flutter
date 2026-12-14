import 'package:flutter/material.dart';

import '../app_dependencies.dart';
import '../design/component_tokens.dart';
import '../design/tokens.dart';
import '../domain/qr_png.dart';
import '../l10n/generated/app_localizations.dart';
import 'snackbar_service.dart';

/// Download PNG and Print buttons under a public QR code (S116). Owner pages only; the caller decides
/// which codes get them (never the referee code).
///
/// Shown only when `Dependencies.fileDownload.isSupported` is true (web); elsewhere it builds nothing.
/// The code is rendered to a PNG on each tap ([renderQrPng]) with [caption] under it. Download saves
/// `gamegrid-<kebab>-qr.png` from [fileBaseName]; Print hands the PNG, [caption] and [url] to the print
/// layout. A failure shows a snackbar. While one action runs both buttons are disabled, so a double tap
/// cannot start a second render.
///
/// Both buttons keep the 48 dp minimum tap target, and the row wraps, so the labels never overflow.
class QrActions extends StatefulWidget {
  const QrActions({
    super.key,
    required this.url,
    required this.caption,
    required this.fileBaseName,
  });

  /// The payload of the QR code (the public URL); printed as text under the code.
  final String url;

  /// Text drawn under the code in the PNG and in the print layout (league or match name).
  final String caption;

  /// Source of the download file name (`gamegrid-<kebab>-qr.png`); the league or match name.
  final String fileBaseName;

  @override
  State<QrActions> createState() => _QrActionsState();
}

class _QrActionsState extends State<QrActions> {
  bool _busy = false;

  Future<void> _download() async {
    final files = Dependencies.of(context).fileDownload;
    final l10n = AppLocalizations.of(context);
    final ok = await _run(() async {
      final png = await renderQrPng(data: widget.url, caption: widget.caption);
      return files.saveBytes(png, qrFileName(widget.fileBaseName), 'image/png');
    });
    if (!ok && mounted) {
      const SnackbarService().showError(context, l10n.qrDownloadFailed);
    }
  }

  Future<void> _print() async {
    final files = Dependencies.of(context).fileDownload;
    final l10n = AppLocalizations.of(context);
    final ok = await _run(() async {
      final png = await renderQrPng(data: widget.url, caption: widget.caption);
      return files.printPage(png: png, title: widget.caption, url: widget.url);
    });
    if (!ok && mounted) {
      const SnackbarService().showError(context, l10n.qrPrintUnavailable);
    }
  }

  /// Runs [action] unless another one is in flight. Returns false when the action failed or threw.
  Future<bool> _run(Future<bool> Function() action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await action();
    } catch (_) {
      // Rendering or the browser call failed: reported to the owner as the snackbar of the caller.
      ok = false;
    }
    if (mounted) setState(() => _busy = false);
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    if (!Dependencies.of(context).fileDownload.isSupported) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final tokens = AppComponentTokens.controlMinHeight;
    final buttonStyle = FilledButton.styleFrom(minimumSize: Size(0, tokens));
    final onPressed = _busy ? null : _download;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        FilledButton.tonalIcon(
          onPressed: onPressed,
          icon: const Icon(Icons.download),
          label: Text(l10n.qrDownload),
          style: buttonStyle,
        ),
        FilledButton.tonalIcon(
          onPressed: _busy ? null : _print,
          icon: const Icon(Icons.print),
          label: Text(l10n.qrPrint),
          style: buttonStyle,
        ),
      ],
    );
  }
}
