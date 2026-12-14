import 'dart:typed_data';

import 'file_download.dart';

/// [FileDownloadService] for every non-web platform (S116): nothing is saved or printed, so the
/// download and print actions stay hidden.
class StubFileDownloadService implements FileDownloadService {
  const StubFileDownloadService();

  @override
  bool get isSupported => false;

  @override
  Future<bool> saveBytes(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async => false;

  @override
  Future<bool> printPage({
    required Uint8List png,
    required String title,
    required String url,
  }) async => false;
}

/// The factory `app_bootstrap.dart` calls (see `file_download_factory.dart`).
FileDownloadService createFileDownloadService() =>
    const StubFileDownloadService();
