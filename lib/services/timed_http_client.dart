import 'dart:async';

import 'package:http/http.dart' as http;

/// Longest a single request may wait for its response headers (S52). Past this, the call fails with
/// a Network error, so no screen waits longer in `loading`. The body is not bounded (see the class
/// comment).
const Duration requestTimeout = Duration(seconds: 15);

/// The HTTP client every Supabase request uses (PostgREST, Auth, RPC), so the timeout lives in one
/// place (S52). It wraps [inner] and fails a [send] that gets no response headers within [timeout]
/// with [http.RequestAbortedException].
///
/// Known limit: only the wait for headers is bounded. A server that sends headers and then stalls
/// the body is not cut off here, and the inner request is not cancelled on timeout. The connectivity
/// probe does not use this client (it owns a short-lived client, see `SupabaseConnectivityProbe`).
///
/// The abort type is deliberate: postgrest retries GET requests that throw an [Exception] (up to
/// three times, with back-off), but rethrows a [http.RequestAbortedException] at once. A stalled
/// read therefore fails after one [requestTimeout], not four. `mapError` turns it into Network.
class TimedHttpClient extends http.BaseClient {
  TimedHttpClient(this._inner, {this.timeout = requestTimeout});

  final http.Client _inner;
  final Duration timeout;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _inner
        .send(request)
        .timeout(
          timeout,
          onTimeout: () => throw http.RequestAbortedException(request.url),
        );
  }

  @override
  void close() => _inner.close();
}
