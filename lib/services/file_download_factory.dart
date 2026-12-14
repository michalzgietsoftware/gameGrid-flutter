// Picks the web implementation when compiled for the browser (dart.library.js_interop), the stub
// everywhere else. Only `app_bootstrap.dart` calls the factory.
export 'file_download_stub.dart'
    if (dart.library.js_interop) 'file_download_web.dart';
