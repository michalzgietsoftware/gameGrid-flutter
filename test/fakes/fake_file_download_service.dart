import 'dart:typed_data';

import 'package:game_grid/services/file_download.dart';

/// In-memory [FileDownloadService] (S116). Records every call in [saves] and [prints] and returns
/// [saveResult] / [printResult]; [isSupported] is settable so tests can show the web or the stub path.
class FakeFileDownloadService implements FileDownloadService {
  FakeFileDownloadService({
    this.isSupported = true,
    this.saveResult = true,
    this.printResult = true,
  });

  @override
  bool isSupported;

  bool saveResult;
  bool printResult;

  /// Every `saveBytes` call as (fileName, mimeType, bytes).
  final List<({String fileName, String mimeType, Uint8List bytes})> saves = [];

  /// Every `printPage` call as (title, url, png).
  final List<({String title, String url, Uint8List png})> prints = [];

  @override
  Future<bool> saveBytes(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async {
    saves.add((fileName: fileName, mimeType: mimeType, bytes: bytes));
    return saveResult;
  }

  @override
  Future<bool> printPage({
    required Uint8List png,
    required String title,
    required String url,
  }) async {
    prints.add((title: title, url: url, png: png));
    return printResult;
  }
}
