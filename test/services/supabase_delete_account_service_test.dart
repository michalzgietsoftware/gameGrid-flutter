import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/services/supabase/supabase_auth_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockClient extends Mock implements SupabaseClient {}

class _MockAuth extends Mock implements GoTrueClient {}

class _MockFunctions extends Mock implements FunctionsClient {}

class _MockUser extends Mock implements User {}

/// The delete-account status codes (S134) to AppError.
void main() {
  AppError mapped(int status, Object? details) => mapDeleteAccountError(
    FunctionException(status: status, details: details),
    StackTrace.empty,
  );

  group('mapDeleteAccountError', () {
    test(
      '401 invalid_credentials is a wrong password on the password field',
      () {
        final error = mapped(401, {'error': 'invalid_credentials'});
        expect(error, isA<Validation>());
        expect((error as Validation).fieldErrors, {'password': 'invalid'});
      },
    );

    test('any other 401 is Unauthenticated (dead token)', () {
      expect(mapped(401, {'error': 'invalid_token'}), const Unauthenticated());
      expect(mapped(401, {'error': 'missing_token'}), const Unauthenticated());
      expect(mapped(401, null), const Unauthenticated());
    });

    test('403 is Forbidden (anonymous or no e-mail account)', () {
      expect(
        mapped(403, {'error': 'anonymous_not_allowed'}),
        const Forbidden(),
      );
      expect(mapped(403, {'error': 'no_email_account'}), const Forbidden());
    });

    test('429 is the rate limit conflict', () {
      expect(
        mapped(429, {'error': 'rate_limited'}),
        const Conflict(ConflictKind.rateLimited),
      );
    });

    test('400 and 500 are Unknown', () {
      expect(mapped(400, {'error': 'invalid_body'}), isA<Unknown>());
      expect(mapped(500, {'error': 'internal'}), isA<Unknown>());
    });
  });

  group('SupabaseAuthService.deleteAccount', () {
    late _MockAuth auth;
    late _MockFunctions functions;
    late SupabaseAuthService service;

    setUp(() {
      auth = _MockAuth();
      functions = _MockFunctions();
      final client = _MockClient();
      when(() => client.auth).thenReturn(auth);
      when(() => client.functions).thenReturn(functions);
      final user = _MockUser();
      when(() => user.id).thenReturn('user-1');
      when(() => user.email).thenReturn('player@example.com');
      when(() => auth.currentUser).thenReturn(user);
      service = SupabaseAuthService(
        provider: SupabaseProvider(client: client),
        siteUrl: 'https://gamegrid.test',
        isWeb: true,
      );
    });

    test('no session is Unauthenticated without a request', () async {
      when(() => auth.currentUser).thenReturn(null);

      final result = await service.deleteAccount('pw');

      expect(result, isA<Err<void>>());
      verifyNever(() => functions.invoke(any(), body: any(named: 'body')));
    });

    test('204 is Ok and the local session is left to the caller', () async {
      when(() => functions.invoke(any(), body: any(named: 'body')))
          .thenAnswer((_) async => FunctionResponse(data: null, status: 204));

      final result = await service.deleteAccount('pw');

      expect(result, isA<Ok<void>>());
      verify(() => functions.invoke('delete-account', body: {'password': 'pw'}))
          .called(1);
      verifyNever(() => auth.signOut());
    });

    test('a wrong password does not end the session', () async {
      when(() => functions.invoke(any(), body: any(named: 'body'))).thenThrow(
        FunctionException(
          status: 401,
          details: {'error': 'invalid_credentials'},
        ),
      );

      final result = await service.deleteAccount('wrong');

      expect(result, isA<Err<void>>());
      verifyNever(() => auth.signOut());
    });
  });
}
