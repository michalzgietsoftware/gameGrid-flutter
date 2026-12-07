import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/services/supabase/supabase_auth_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockClient extends Mock implements SupabaseClient {}

class _MockAuth extends Mock implements GoTrueClient {}

class _MockUser extends Mock implements User {}

class _MockSession extends Mock implements Session {}

class _MockUserResponse extends Mock implements UserResponse {}

const _siteUrl = 'https://gamegrid.test';
const _email = 'player@example.com';

AppError _errorOf<T>(Result<T> result) => switch (result) {
  Err<T>(:final error) => error,
  Ok<T>() => fail('expected an Err, got $result'),
};

void main() {
  late _MockAuth auth;
  late SupabaseAuthService service;

  setUpAll(() {
    registerFallbackValue(UserAttributes());
  });

  setUp(() {
    auth = _MockAuth();
    final client = _MockClient();
    when(() => client.auth).thenReturn(auth);
    service = SupabaseAuthService(
      provider: SupabaseProvider(client: client),
      siteUrl: _siteUrl,
    );
  });

  _MockUser mockUser({String? emailConfirmedAt}) {
    final user = _MockUser();
    when(() => user.id).thenReturn('user-1');
    when(() => user.email).thenReturn(_email);
    when(() => user.emailConfirmedAt).thenReturn(emailConfirmedAt);
    return user;
  }

  AuthApiException invalidCredentials() =>
      AuthApiException('Invalid login credentials', statusCode: '400');

  group('signIn', () {
    test('success maps the user and parses the confirmation time', () async {
      final user = mockUser(emailConfirmedAt: '2026-12-01T10:00:00Z');
      when(() => auth.signInWithPassword(email: _email, password: 'pw'))
          .thenAnswer((_) async => AuthResponse(user: user));

      final result = await service.signIn(_email, 'pw');

      expect(
        result.valueOrNull,
        AppUser(
          id: 'user-1',
          email: _email,
          emailConfirmedAt: DateTime.parse('2026-12-01T10:00:00Z'),
        ),
      );
    });

    test('a short password is not pre-validated', () async {
      final user = mockUser();
      when(() => auth.signInWithPassword(email: _email, password: '1'))
          .thenAnswer((_) async => AuthResponse(user: user));

      final result = await service.signIn(_email, '1');

      expect(result, isA<Ok<AppUser>>());
    });

    test('a wrong password is a generic Validation', () async {
      when(() => auth.signInWithPassword(email: _email, password: 'bad'))
          .thenThrow(invalidCredentials());

      final error = _errorOf(await service.signIn(_email, 'bad'));

      expect(error, isA<Validation>());
      final validation = error as Validation;
      expect(validation.fieldErrors, isEmpty);
      expect(validation.message, isNull);
    });

    test('an unconfirmed email gets the same generic Validation', () async {
      when(() => auth.signInWithPassword(email: _email, password: 'pw'))
          .thenThrow(
            AuthApiException(
              'Email not confirmed',
              statusCode: '400',
              code: 'email_not_confirmed',
            ),
          );

      final error = _errorOf(await service.signIn(_email, 'pw'));

      expect(error, isA<Validation>());
      expect((error as Validation).message, isNull);
    });

    test('a fetch failure is Network', () async {
      when(() => auth.signInWithPassword(email: _email, password: 'pw'))
          .thenThrow(AuthRetryableFetchException(message: 'offline'));

      final error = _errorOf(await service.signIn(_email, 'pw'));

      expect(error, isA<Network>());
    });
  });

  group('signUp', () {
    test('returns signedIn when a session comes back', () async {
      when(
        () => auth.signUp(
          email: _email,
          password: 'pw',
          emailRedirectTo: _siteUrl,
        ),
      ).thenAnswer(
        (_) async => AuthResponse(session: _MockSession(), user: mockUser()),
      );

      final result = await service.signUp(_email, 'pw');

      expect(result.valueOrNull, RegistrationOutcome.signedIn);
    });

    test('returns needsEmailVerification without a session', () async {
      when(
        () => auth.signUp(
          email: _email,
          password: 'pw',
          emailRedirectTo: _siteUrl,
        ),
      ).thenAnswer((_) async => AuthResponse(user: mockUser()));

      final result = await service.signUp(_email, 'pw');

      expect(result.valueOrNull, RegistrationOutcome.needsEmailVerification);
    });
  });

  group('requestPasswordReset', () {
    test('returns Ok and passes the site URL as redirectTo', () async {
      when(() => auth.resetPasswordForEmail(_email, redirectTo: _siteUrl))
          .thenAnswer((_) async {});

      final result = await service.requestPasswordReset(_email);

      expect(result, isA<Ok<void>>());
      verify(() => auth.resetPasswordForEmail(_email, redirectTo: _siteUrl))
          .called(1);
    });

    test('returns Ok for an unknown email (anti-enumeration)', () async {
      when(
        () => auth.resetPasswordForEmail(
          any(),
          redirectTo: any(named: 'redirectTo'),
        ),
      ).thenThrow(AuthApiException('User not found', statusCode: '400'));

      final result = await service.requestPasswordReset('nobody@example.com');

      expect(result, isA<Ok<void>>());
    });

    test('returns Network when the request cannot reach the server', () async {
      when(
        () => auth.resetPasswordForEmail(
          any(),
          redirectTo: any(named: 'redirectTo'),
        ),
      ).thenThrow(AuthRetryableFetchException(message: 'offline'));

      final error = _errorOf(await service.requestPasswordReset(_email));

      expect(error, isA<Network>());
    });
  });

  group('setNewPassword', () {
    test('updates the password without re-auth or sign-out', () async {
      when(() => auth.updateUser(any()))
          .thenAnswer((_) async => _MockUserResponse());

      final result = await service.setNewPassword('new-pw');

      expect(result, isA<Ok<void>>());
      final captured = verify(() => auth.updateUser(captureAny())).captured;
      expect((captured.single as UserAttributes).password, 'new-pw');
      verifyNever(
        () => auth.signInWithPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
      verifyNever(() => auth.signOut());
    });
  });

  group('changePassword', () {
    test('no current user is Unauthenticated', () async {
      when(() => auth.currentUser).thenReturn(null);

      final error = _errorOf(await service.changePassword('old', 'new'));

      expect(error, isA<Unauthenticated>());
    });

    test('a wrong old password is Validation on oldPassword', () async {
      final user = mockUser();
      when(() => auth.currentUser).thenReturn(user);
      when(() => auth.signInWithPassword(email: _email, password: 'wrong'))
          .thenThrow(invalidCredentials());

      final error = _errorOf(await service.changePassword('wrong', 'new'));

      expect(error, isA<Validation>());
      expect((error as Validation).fieldErrors, {'oldPassword': 'invalid'});
      verifyNever(() => auth.updateUser(any()));
      verifyNever(() => auth.signOut());
    });

    test('a failed sign-out after the update still returns Ok', () async {
      final user = mockUser();
      when(() => auth.currentUser).thenReturn(user);
      when(() => auth.signInWithPassword(email: _email, password: 'old'))
          .thenAnswer((_) async => AuthResponse());
      when(() => auth.updateUser(any()))
          .thenAnswer((_) async => _MockUserResponse());
      when(() => auth.signOut()).thenThrow(StateError('network'));

      final result = await service.changePassword('old', 'new');

      expect(result, isA<Ok<void>>());
      verify(() => auth.updateUser(any())).called(1);
    });

    test(
      'success re-authenticates, updates, then signs out in order',
      () async {
        final user = mockUser();
        when(() => auth.currentUser).thenReturn(user);
        when(() => auth.signInWithPassword(email: _email, password: 'old'))
            .thenAnswer((_) async => AuthResponse());
        when(() => auth.updateUser(any()))
            .thenAnswer((_) async => _MockUserResponse());
        when(() => auth.signOut()).thenAnswer((_) async {});

        final result = await service.changePassword('old', 'new');

        expect(result, isA<Ok<void>>());
        verifyInOrder([
          () => auth.signInWithPassword(email: _email, password: 'old'),
          () => auth.updateUser(any()),
          () => auth.signOut(),
        ]);
      },
    );
  });

  group('signOut', () {
    test('an unexpected error is mapped to Unknown, never thrown', () async {
      when(() => auth.signOut()).thenThrow(StateError('boom'));

      final error = _errorOf(await service.signOut());

      expect(error, isA<Unknown>());
    });
  });

  group('currentUser', () {
    test('maps the Supabase user', () {
      final user = mockUser(emailConfirmedAt: '2026-12-01T10:00:00Z');
      when(() => auth.currentUser).thenReturn(user);

      expect(service.currentUser?.id, 'user-1');
      expect(service.currentUser?.email, _email);
    });

    test('is null without a session', () {
      when(() => auth.currentUser).thenReturn(null);
      expect(service.currentUser, isNull);
    });

    test(
      'is null when the client cannot be read (Supabase not initialised)',
      () {
        final client = _MockClient();
        when(() => client.auth).thenThrow(StateError('not initialised'));
        final broken = SupabaseAuthService(
          provider: SupabaseProvider(client: client),
          siteUrl: _siteUrl,
        );

        expect(broken.currentUser, isNull);
      },
    );
  });

  group('events', () {
    test(
      'maps auth events and keeps the initial session as signedIn or signedOut',
      () async {
        final source = StreamController<AuthState>.broadcast();
        addTearDown(source.close);
        when(() => auth.onAuthStateChange).thenAnswer((_) => source.stream);
        final session = _MockSession();

        final future = service.events.take(6).toList();
        source.add(AuthState(AuthChangeEvent.initialSession, null));
        source.add(AuthState(AuthChangeEvent.initialSession, session));
        source.add(AuthState(AuthChangeEvent.userUpdated, session));
        source.add(AuthState(AuthChangeEvent.signedIn, session));
        source.add(AuthState(AuthChangeEvent.passwordRecovery, session));
        source.add(AuthState(AuthChangeEvent.tokenRefreshed, session));
        source.add(AuthState(AuthChangeEvent.mfaChallengeVerified, session));
        source.add(AuthState(AuthChangeEvent.signedOut, null));

        expect(await future, [
          AuthEvent.signedOut,
          AuthEvent.signedIn,
          AuthEvent.signedIn,
          AuthEvent.passwordRecovery,
          AuthEvent.tokenRefreshed,
          AuthEvent.signedOut,
        ]);
      },
    );
  });
}
