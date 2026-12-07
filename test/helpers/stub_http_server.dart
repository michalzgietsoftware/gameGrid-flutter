import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Loopback HTTP server for tests that drive a real HTTP client (for example PostgREST through
/// `SupabaseClient`). It records every request and answers with [queue] first (one reply per request,
/// in order), then with [reply]. Set them before the call. Call [stop] from tearDown.
class StubReply {
  const StubReply(this.status, this.body);

  final int status;
  final Object body;
}

class StubRequest {
  StubRequest({
    required this.method,
    required this.path,
    required this.query,
    required this.accept,
    required this.prefer,
    required this.body,
  });

  final String method;
  final String path;
  final Map<String, String> query;
  final String accept;
  final String prefer;

  /// Decoded JSON body, or null when the request had none.
  final Object? body;
}

class StubHttpServer {
  HttpServer? _server;
  final List<StubRequest> requests = [];
  StubReply reply = const StubReply(200, []);

  /// Replies for the next requests, in order; [reply] answers once this is empty.
  final List<StubReply> queue = [];

  Future<void> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    server.listen((request) async {
      final raw = await utf8.decoder.bind(request).join();
      requests.add(
        StubRequest(
          method: request.method,
          path: request.uri.path,
          query: request.uri.queryParameters,
          accept: request.headers.value('accept') ?? '',
          prefer: request.headers.value('prefer') ?? '',
          body: raw.isEmpty ? null : jsonDecode(raw),
        ),
      );
      final next = queue.isEmpty ? reply : queue.removeAt(0);
      request.response
        ..statusCode = next.status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(next.body));
      await request.response.close();
    });
  }

  String get url => 'http://127.0.0.1:${_server!.port}';

  /// The only request made; fails when there were none or several.
  StubRequest single() {
    expect(requests, hasLength(1));
    return requests.single;
  }

  Future<void> stop() async => _server?.close(force: true);
}
