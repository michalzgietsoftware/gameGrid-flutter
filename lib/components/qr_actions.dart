import 'package:flutter/material.dart';

import '../app_dependencies.dart';
import '../design/component_tokens.dart';
import '../design/tokens.dart';
import '../domain/qr_png.dart';
import '../l10n/generated/app_localizations.dart';
import 'snackbar_service.dart';
import 'app_tonal_button.dart';

/// Download and print of a public QR code (S116, S118). Owner pages only; the caller decides which
/// codes get them (never the referee code).
///
/// There is one implementation of both actions: [QrActionRunner] renders the PNG, saves or prints it,
/// and shows the failure snackbar. The buttons ([QrDownloadButton], [QrPrintButton]) share a runner, so
/// while one action runs every button on that runner is disabled. [QrActions] is the two-button row
/// under a code (match page, QR dialog); the league share row (S118) builds the same buttons itself.
///
/// The callers show the buttons only when `Dependencies.fileDownload.isSupported` is true (web).
/// Every button keeps the 48 dp minimum tap target.
class QrActions extends StatefulWidget {
  const QrActions({
    super.key,
    required this.url,
    required this.caption,
    required this.fileBaseName,
    this.leading = const [],
  });

  /// Widgets placed before Download and Print in the same row (the match page puts Copy link
  /// there). They stay when the platform has no file downloads.
  final List<Widget> leading;

  /// The payload of the QR code (the public URL); printed as text under the code.
  final String url;

  /// Text drawn under the code in the PNG and in the print layout (league or match name).
  final String caption;

  /// Source of the download file name (`smyle-<kebab>-qr.png`); the league or match name.
  final String fileBaseName;

  @override
  State<QrActions> createState() => _QrActionsState();
}

class _QrActionsState extends State<QrActions> {
  final QrActionRunner _runner = QrActionRunner();

  @override
  void dispose() {
    _runner.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final supported = Dependencies.of(context).fileDownload.isSupported;
    if (!supported && widget.leading.isEmpty) return const SizedBox.shrink();
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        ...widget.leading,
        if (supported) ...[
          QrDownloadButton(
            runner: _runner,
            url: widget.url,
            caption: widget.caption,
            fileBaseName: widget.fileBaseName,
          ),
          QrPrintButton(
            runner: _runner,
            url: widget.url,
            caption: widget.caption,
          ),
        ],
      ],
    );
  }
}

/// The download and print logic of a QR code, with one busy flag (S118).
///
/// [download] renders the code to a PNG ([renderQrPng]) with [caption] under it and saves
/// `smyle-<kebab>-qr.png` from [fileBaseName]; [print] hands the PNG, [caption] and [url] to the
/// print layout. A failure shows a snackbar. A second action while one is in flight does nothing.
class QrActionRunner {
  final ValueNotifier<bool> busy = ValueNotifier<bool>(false);
  bool _disposed = false;

  /// Renders the code and saves it as a PNG. Failures show `qrDownloadFailed`.
  Future<void> download(
    BuildContext context, {
    required String url,
    required String caption,
    required String fileBaseName,
  }) async {
    final files = Dependencies.of(context).fileDownload;
    final l10n = AppLocalizations.of(context);
    final ok = await _run(() async {
      final png = await renderQrPng(data: url, caption: caption);
      return files.saveBytes(png, qrFileName(fileBaseName), 'image/png');
    });
    if (!ok && context.mounted) {
      const SnackbarService().showError(context, l10n.qrDownloadFailed);
    }
  }

  /// Renders the code and opens the print layout. Failures show `qrPrintUnavailable`.
  Future<void> print(
    BuildContext context, {
    required String url,
    required String caption,
  }) async {
    final files = Dependencies.of(context).fileDownload;
    final l10n = AppLocalizations.of(context);
    final ok = await _run(() async {
      final png = await renderQrPng(data: url, caption: caption);
      return files.printPage(png: png, title: caption, url: url);
    });
    if (!ok && context.mounted) {
      const SnackbarService().showError(context, l10n.qrPrintUnavailable);
    }
  }

  /// Runs [action] unless another one is in flight. Returns false when the action failed or threw.
  Future<bool> _run(Future<bool> Function() action) async {
    if (busy.value) return false;
    _setBusy(true);
    var ok = false;
    try {
      ok = await action();
    } catch (_) {
      // Rendering or the browser call failed: the caller shows the snackbar.
      ok = false;
    }
    _setBusy(false);
    return ok;
  }

  void _setBusy(bool value) {
    if (!_disposed) busy.value = value;
  }

  /// Releases the notifier. Call from the owner's `dispose`; an action still running ends quietly.
  void dispose() {
    _disposed = true;
    busy.dispose();
  }
}

/// Tonal "Download QR" button of a [QrActionRunner] (S118). Disabled while any action on the runner runs.
class QrDownloadButton extends StatelessWidget {
  const QrDownloadButton({
    super.key,
    required this.runner,
    required this.url,
    required this.caption,
    required this.fileBaseName,
  });

  final QrActionRunner runner;
  final String url;
  final String caption;
  final String fileBaseName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: runner.busy,
      builder: (context, busy, _) => AppTonalButton(
        onPressed: busy
            ? null
            : () => runner.download(
                context,
                url: url,
                caption: caption,
                fileBaseName: fileBaseName,
              ),
        icon: const Icon(Icons.download),
        label: Text(l10n.qrDownload),
        minimumSize: const Size(0, AppComponentTokens.controlMinHeight),
      ),
    );
  }
}

/// Tonal "Print QR" button of a [QrActionRunner] (S118). Disabled while any action on the runner runs.
class QrPrintButton extends StatelessWidget {
  const QrPrintButton({
    super.key,
    required this.runner,
    required this.url,
    required this.caption,
  });

  final QrActionRunner runner;
  final String url;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: runner.busy,
      builder: (context, busy, _) => AppTonalButton(
        onPressed: busy
            ? null
            : () => runner.print(context, url: url, caption: caption),
        icon: const Icon(Icons.print),
        label: Text(l10n.qrPrint),
        minimumSize: const Size(0, AppComponentTokens.controlMinHeight),
      ),
    );
  }
}
