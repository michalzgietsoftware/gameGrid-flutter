import 'dart:js_interop';

@JS('window.location.replace')
external void _replace(JSString url);

/// Replaces the current document with [url] (no history entry, a full page load).
void replaceLocation(String url) => _replace(url.toJS);
