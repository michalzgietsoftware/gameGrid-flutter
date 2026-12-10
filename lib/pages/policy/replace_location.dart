// Full-page replace of the browser location (web only). The web build uses dart:js_interop, the
// rest of the platforms get a no-op stub (see PolicyRedirectPage, which only calls it on web).
export 'replace_location_stub.dart'
    if (dart.library.js_interop) 'replace_location_web.dart';
