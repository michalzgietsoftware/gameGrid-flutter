import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'file_download.dart';

/// Web [FileDownloadService] (S116) using only `dart:js_interop` and `dart:js_interop_unsafe`:
/// no `dart:html`, no `package:web`. Every failure returns false; nothing is thrown to the caller.
class WebFileDownloadService implements FileDownloadService {
  const WebFileDownloadService();

  @override
  bool get isSupported => true;

  @override
  Future<bool> saveBytes(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async {
    try {
      final parts = <JSAny>[bytes.toJS].toJS;
      final blobOptions = JSObject()..setProperty('type'.toJS, mimeType.toJS);
      final blob = globalContext
          .getProperty<JSFunction>('Blob'.toJS)
          .callAsConstructor<JSObject>(parts, blobOptions);
      final urlApi = globalContext.getProperty<JSObject>('URL'.toJS);
      final objectUrl = urlApi
          .callMethod<JSString>('createObjectURL'.toJS, blob)
          .toDart;
      final document = globalContext.getProperty<JSObject>('document'.toJS);
      final body = document.getProperty<JSObject>('body'.toJS);
      final anchor = document.callMethod<JSObject>(
        'createElement'.toJS,
        'a'.toJS,
      );
      anchor
        ..setProperty('href'.toJS, objectUrl.toJS)
        ..setProperty('download'.toJS, fileName.toJS)
        ..setProperty('style'.toJS, 'display:none'.toJS);
      body.callMethod<JSAny?>('appendChild'.toJS, anchor);
      anchor.callMethod<JSAny?>('click'.toJS);
      anchor.callMethod<JSAny?>('remove'.toJS);
      // The browser reads the blob when the click starts the download; revoke after a short delay so
      // slow browsers still have it.
      Timer(const Duration(seconds: 10), () {
        try {
          urlApi.callMethod<JSAny?>('revokeObjectURL'.toJS, objectUrl.toJS);
        } catch (_) {}
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> printPage({
    required Uint8List png,
    required String title,
    required String url,
  }) async {
    JSObject? frame;
    try {
      final document = globalContext.getProperty<JSObject>('document'.toJS);
      final body = document.getProperty<JSObject>('body'.toJS);
      final dataUrl = 'data:image/png;base64,${base64Encode(png)}';
      frame = document.callMethod<JSObject>(
        'createElement'.toJS,
        'iframe'.toJS,
      );
      frame
        ..setProperty(
          'style'.toJS,
          'position:fixed;right:0;bottom:0;width:0;height:0;border:0'.toJS,
        )
        ..setProperty('srcdoc'.toJS, _printDocument(dataUrl, title, url).toJS);
      // Print only after the image in the frame has loaded, otherwise the sheet can be blank.
      final loaded = Completer<void>();
      frame.setProperty(
        'onload'.toJS,
        (() {
          if (!loaded.isCompleted) loaded.complete();
        }).toJS,
      );
      body.callMethod<JSAny?>('appendChild'.toJS, frame);
      await loaded.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () {},
      );
      final window = frame.getProperty<JSObject>('contentWindow'.toJS);
      window.callMethod<JSAny?>('focus'.toJS);
      window.callMethod<JSAny?>('print'.toJS);
      // print() may return before the preview is built (Safari, maybe Firefox), so the frame stays
      // until the print dialog closes or the fallback timer fires.
      _removeFrameAfterPrint(window, frame);
      return true;
    } catch (_) {
      _removeFrame(frame);
      return false;
    }
  }

  /// Removes [frame] on the frame window's `afterprint` event, or after 60 s if that event never
  /// comes. Removal is idempotent: whichever comes first wins and the other one does nothing.
  void _removeFrameAfterPrint(JSObject window, JSObject frame) {
    var done = false;
    Timer? fallback;
    late final JSFunction listener;
    void finish() {
      if (done) return;
      done = true;
      fallback?.cancel();
      try {
        window.callMethod<JSAny?>(
          'removeEventListener'.toJS,
          'afterprint'.toJS,
          listener,
        );
      } catch (_) {}
      _removeFrame(frame);
    }

    listener = finish.toJS;
    try {
      window.callMethod<JSAny?>(
        'addEventListener'.toJS,
        'afterprint'.toJS,
        listener,
      );
    } catch (_) {}
    fallback = Timer(const Duration(seconds: 60), finish);
  }

  void _removeFrame(JSObject? frame) {
    if (frame == null) return;
    try {
      frame.callMethod<JSAny?>('remove'.toJS);
    } catch (_) {}
  }
}

/// The print-only document: the code, the caption and the URL as text. No app chrome.
String _printDocument(String dataUrl, String title, String url) {
  final safeTitle = const HtmlEscape().convert(title);
  final safeUrl = const HtmlEscape().convert(url);
  final safeSrc = const HtmlEscape(HtmlEscapeMode.attribute).convert(dataUrl);
  return '<!doctype html><html><head><meta charset="utf-8"><title>$safeTitle</title>'
      '<style>body{margin:0;font-family:sans-serif;text-align:center;}'
      'img{width:100%;max-width:190mm;height:auto;}'
      'p{margin:6mm 0 0;font-size:14pt;font-weight:600;}'
      '.url{font-size:11pt;font-weight:400;word-break:break-all;}</style></head>'
      '<body><img src="$safeSrc" alt="">'
      '<p>$safeTitle</p><p class="url">$safeUrl</p></body></html>';
}

/// The factory `app_bootstrap.dart` calls (see `file_download_factory.dart`).
FileDownloadService createFileDownloadService() =>
    const WebFileDownloadService();
