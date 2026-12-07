import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/services/error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Stands in for package:http ClientException, whose toString() starts with its class name.
class _FakeHttpClientException implements Exception {
  @override
  String toString() => 'ClientException: connection reset';
}

PostgrestException _pg(String? code, [String message = 'boom']) =>
    PostgrestException(message: message, code: code);

final _stackTrace = StackTrace.current;

void main() {
  // Table-driven: each thrown value and the AppError it must map to.
  final cases = <String, (Object, Matcher)>{
    'postgres 23505 unique violation': (
      _pg('23505'),
      isA<Conflict>().having(
        (e) => e.kind,
        'kind',
        ConflictKind.duplicateTeamName,
      ),
    ),
    'postgres 42501 insufficient privilege': (_pg('42501'), isA<Forbidden>()),
    'postgres 42501 is also used for RLS rejections': (
      _pg(null, 'new row violates row-level security policy'),
      isA<Forbidden>(),
    ),
    'PostgREST PGRST116 no rows': (_pg('PGRST116'), isA<NotFound>()),
    'postgres P0001 trigger exception': (
      _pg('P0001', 'total sets must be between 3 and 5'),
      isA<Validation>().having(
        (e) => e.message,
        'message',
        'total sets must be between 3 and 5',
      ),
    ),
    'unrecognised postgres code': (_pg('XX000'), isA<Unknown>()),
    'auth 400 bad request': (
      const AuthException('Invalid input', statusCode: '400'),
      isA<Validation>().having((e) => e.message, 'message', 'Invalid input'),
    ),
    'auth 422 unprocessable': (
      const AuthException('Weak password', statusCode: '422'),
      isA<Validation>(),
    ),
    'auth 401 unauthorized': (
      const AuthException('Bad token', statusCode: '401'),
      isA<Unauthenticated>(),
    ),
    'auth 403 forbidden': (
      const AuthException('Not allowed', statusCode: '403'),
      isA<Unauthenticated>(),
    ),
    'auth 500 server error': (
      const AuthException('Oops', statusCode: '500'),
      isA<Unknown>(),
    ),
    'auth without status code': (const AuthException('Oops'), isA<Unknown>()),
    'socket failure': (const SocketException('no route'), isA<Network>()),
    'http client failure': (_FakeHttpClientException(), isA<Network>()),
    'timeout': (TimeoutException('slow'), isA<Network>()),
    'anything else': (StateError('bad state'), isA<Unknown>()),
    'already an AppError passes through': (const NotFound(), isA<NotFound>()),
  };

  for (final entry in cases.entries) {
    test('maps ${entry.key}', () {
      final (input, expected) = entry.value;
      expect(mapError(input, _stackTrace), expected);
    });
  }

  test('Unknown keeps the original cause', () {
    final cause = StateError('bad state');

    final mapped = mapError(cause, _stackTrace);

    expect(mapped, isA<Unknown>().having((e) => e.cause, 'cause', cause));
  });
}
