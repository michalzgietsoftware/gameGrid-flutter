import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/services/supabase/supabase_auth_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockClient extends Mock implements SupabaseClient {}

class _MockAuth extends Mock implements GoTrueClient {}

class _MockSession extends Mock implements Session {}

/// Auth event mapping of [SupabaseAuthService.events] (split out of supabase_auth_service_test.dart).
void main() {
  late _MockAuth auth;
  late SupabaseAuthService service;

  setUp(() {
    auth = _MockAuth();
    final client = _MockClient();
    when(() => client.auth).thenReturn(auth);
    service = SupabaseAuthService(
      provider: SupabaseProvider(client: client),
      siteUrl: 'https://gamegrid.test',
      isWeb: true,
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
