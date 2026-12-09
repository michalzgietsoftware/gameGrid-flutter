import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/services/error_mapper.dart';
import 'package:game_grid/services/timed_http_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Inner client whose responses never arrive, as on a dead connection.
class _HangingClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      Completer<http.StreamedResponse>().future;
}

void main() {
  final uri = Uri.parse('https://example.test/rest/v1/leagues');

  test('a response that arrives in time is passed through', () async {
    final client = TimedHttpClient(
      MockClient((request) async => http.Response('[]', 200)),
    );
    final response = await client.get(uri);
    expect(response.statusCode, 200);
  });

  test('a stalled request is aborted after the timeout', () async {
    final client = TimedHttpClient(
      _HangingClient(),
      timeout: const Duration(milliseconds: 20),
    );
    await expectLater(
      client.get(uri),
      throwsA(isA<http.RequestAbortedException>()),
    );
  });

  test('an aborted request maps to Network, not Unknown', () {
    final error = mapError(http.RequestAbortedException(uri), StackTrace.empty);
    expect(error, isA<Network>());
  });

  test('a fetch failure from auth maps to Network', () {
    final error = mapError(
      AuthRetryableFetchException(message: 'timed out'),
      StackTrace.empty,
    );
    expect(error, isA<Network>());
  });

  test('an expired JWT from PostgREST maps to Unauthenticated', () {
    final error = mapError(
      const PostgrestException(message: 'JWT expired', code: 'PGRST301'),
      StackTrace.empty,
    );
    expect(error, isA<Unauthenticated>());
  });
}
