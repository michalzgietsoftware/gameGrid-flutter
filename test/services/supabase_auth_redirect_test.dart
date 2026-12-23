import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/services/supabase/supabase_auth_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockClient extends Mock implements SupabaseClient {}

class _MockAuth extends Mock implements GoTrueClient {}

const _siteUrl = 'https://gamegrid.test/';
const _email = 'player@example.com';
const _mobileCallback = 'io.gamegrid.app://auth-callback';

/// The redirect targets of the auth emails (S15): web uses the site URL, mobile the deep link.
void main() {
  late _MockAuth auth;
  late _MockClient client;

  setUp(() {
    auth = _MockAuth();
    client = _MockClient();
    when(() => client.auth).thenReturn(auth);
  });

  SupabaseAuthService serviceFor({required bool isWeb}) => SupabaseAuthService(
    provider: SupabaseProvider(client: client),
    siteUrl: _siteUrl,
    isWeb: isWeb,
  );

  void stubSignUp(String redirectTo) {
    when(
      () => auth.signUp(
        email: _email,
        password: 'pw',
        emailRedirectTo: redirectTo,
      ),
    ).thenAnswer((_) async => AuthResponse());
  }

  void stubReset(String redirectTo) {
    when(() => auth.resetPasswordForEmail(_email, redirectTo: redirectTo))
        .thenAnswer((_) async {});
  }

  group('web (isWeb: true)', () {
    test('sign-up confirmation links to <siteUrl>/auth/callback', () async {
      stubSignUp('https://gamegrid.test/auth/callback');

      final result = await serviceFor(isWeb: true).signUp(_email, 'pw');

      expect(result, isA<Ok<RegistrationOutcome>>());
      verify(
        () => auth.signUp(
          email: _email,
          password: 'pw',
          emailRedirectTo: 'https://gamegrid.test/auth/callback',
        ),
      ).called(1);
    });

    test('reset links to <siteUrl>/auth/callback without a query', () async {
      stubReset('https://gamegrid.test/auth/callback');

      final result = await serviceFor(isWeb: true).requestPasswordReset(_email);

      expect(result, isA<Ok<void>>());
      verify(
        () => auth.resetPasswordForEmail(
          _email,
          redirectTo: 'https://gamegrid.test/auth/callback',
        ),
      ).called(1);
    });
  });

  group('client origin (S134, web)', () {
    test('no client: no metadata and the plain callback link', () async {
      stubSignUp('https://gamegrid.test/auth/callback');

      await serviceFor(isWeb: true).signUp(_email, 'pw');

      final captured = verify(
        () => auth.signUp(
          email: _email,
          password: 'pw',
          emailRedirectTo: captureAny(named: 'emailRedirectTo'),
          data: captureAny(named: 'data'),
        ),
      ).captured;
      expect(captured[0], 'https://gamegrid.test/auth/callback');
      expect(captured[1], isNull);
    });

    test(
      'volleyref: the link carries ?client= and the metadata has it',
      () async {
        when(
          () => auth.signUp(
            email: _email,
            password: 'pw',
            emailRedirectTo:
                'https://gamegrid.test/auth/callback?client=volleyref',
            data: any(named: 'data'),
          ),
        ).thenAnswer((_) async => AuthResponse());

        final result = await serviceFor(isWeb: true)
            .signUp(_email, 'pw', client: ClientOrigin.volleyref);

        expect(result, isA<Ok<RegistrationOutcome>>());
        final data = verify(
          () => auth.signUp(
            email: _email,
            password: 'pw',
            emailRedirectTo: any(named: 'emailRedirectTo'),
            data: captureAny(named: 'data'),
          ),
        ).captured.single;
        expect(data, {'client': 'volleyref'});
      },
    );

    test('volleyref reset: the link carries ?client=volleyref', () async {
      stubReset('https://gamegrid.test/auth/callback?client=volleyref');

      final result = await serviceFor(isWeb: true)
          .requestPasswordReset(_email, client: ClientOrigin.volleyref);

      expect(result, isA<Ok<void>>());
      verify(
        () => auth.resetPasswordForEmail(
          _email,
          redirectTo: 'https://gamegrid.test/auth/callback?client=volleyref',
        ),
      ).called(1);
    });
  });

  group('mobile (isWeb: false)', () {
    test('sign-up confirmation uses the deep link', () async {
      stubSignUp(_mobileCallback);

      await serviceFor(isWeb: false).signUp(_email, 'pw');

      verify(
        () => auth.signUp(
          email: _email,
          password: 'pw',
          emailRedirectTo: _mobileCallback,
        ),
      ).called(1);
    });

    test('reset uses the deep link without a query', () async {
      stubReset(_mobileCallback);

      await serviceFor(isWeb: false).requestPasswordReset(_email);

      verify(
        () => auth.resetPasswordForEmail(_email, redirectTo: _mobileCallback),
      ).called(1);
    });

    test('the default flag follows kIsWeb (false on the Dart VM)', () {
      final service = SupabaseAuthService(
        provider: SupabaseProvider(client: client),
        siteUrl: _siteUrl,
      );

      expect(service.isWeb, isFalse);
    });
  });
}
