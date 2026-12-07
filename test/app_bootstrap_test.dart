import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_bootstrap.dart';
import 'package:mocktail/mocktail.dart';
import 'package:game_grid/controllers/locale_controller.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/services/app_config.dart';
import 'package:game_grid/services/supabase/supabase_league_service.dart';
import 'package:game_grid/services/supabase_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fakes/fake_preferences_service.dart';

AppConfig _config({String envName = 'local'}) => AppConfig(
  supabaseUrl: 'http://127.0.0.1:54321',
  supabaseAnonKey: 'k',
  siteUrl: 'http://localhost:8080',
  envName: envName,
);

const _invalid = AppConfig(
  supabaseUrl: '',
  supabaseAnonKey: '',
  siteUrl: '',
  envName: '',
);

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockGoTrue extends Mock implements GoTrueClient {}

/// Records how often Supabase would be initialised. Returns a provider over a mocked client
/// (no session, no events), so `SessionController.start()` runs without the network.
class _InitRecorder {
  int calls = 0;

  Future<SupabaseProvider> call(AppConfig config) async {
    calls++;
    final auth = _MockGoTrue();
    when(() => auth.currentUser).thenReturn(null);
    when(() => auth.onAuthStateChange).thenAnswer((_) => const Stream.empty());
    final client = _MockSupabaseClient();
    when(() => client.auth).thenReturn(auth);
    return SupabaseProvider(client: client);
  }
}

void _expectFlags(FeatureFlags flags, {required bool on}) {
  expect(flags.registerAccount, on, reason: 'registerAccount');
  expect(flags.deleteLeague, on, reason: 'deleteLeague');
  expect(flags.lifecycle, on, reason: 'lifecycle');
  expect(flags.detailPages, on, reason: 'detailPages');
}

void main() {
  test('a stored locale is restored into the LocaleController', () async {
    final prefs = FakePreferencesService({LocaleController.prefKey: 'pl'});

    final boot = await bootstrapApp(config: _invalid, preferences: prefs);

    expect(boot.localeController.locale, const Locale('pl'));
  });

  test('no stored locale leaves the system locale in place', () async {
    final boot = await bootstrapApp(
      config: _invalid,
      preferences: FakePreferencesService(),
    );

    expect(boot.localeController.locale, isNull);
  });

  test('build info comes from the config (APP_VERSION and ENV_NAME)', () async {
    final boot = await bootstrapApp(
      config: const AppConfig(
        supabaseUrl: '',
        supabaseAnonKey: '',
        siteUrl: '',
        envName: 'integration',
        appVersion: 'v0.1.2-dev.1',
      ),
      preferences: FakePreferencesService(),
    );

    expect(boot.dependencies.buildInfo.version, 'v0.1.2-dev.1');
    expect(boot.dependencies.buildInfo.envName, 'integration');
  });

  test('the league service is the Supabase one (S19 wiring)', () async {
    final boot = await bootstrapApp(
      config: _config(),
      preferences: FakePreferencesService(),
      initializeSupabase: _InitRecorder().call,
    );

    expect(boot.dependencies.leagues, isA<SupabaseLeagueService>());
  });

  test(
    'without config the league service is still built and makes no call',
    () async {
      final boot = await bootstrapApp(
        config: _invalid,
        preferences: FakePreferencesService(),
      );

      expect(boot.dependencies.leagues, isA<SupabaseLeagueService>());
    },
  );

  test('the dependencies carry the same preferences instance', () async {
    final prefs = FakePreferencesService();

    final boot = await bootstrapApp(config: _invalid, preferences: prefs);

    expect(boot.dependencies.preferences, same(prefs));
  });

  for (final env in ['local', 'integration', 'prod']) {
    test('flags are all on for ENV_NAME=$env', () async {
      final boot = await bootstrapApp(
        config: _config(envName: env),
        preferences: FakePreferencesService(),
        initializeSupabase: _InitRecorder().call,
      );

      _expectFlags(boot.dependencies.flags, on: true);
    });
  }

  test('flags are all off when ENV_NAME is unknown', () async {
    final boot = await bootstrapApp(
      config: _config(envName: 'staging'),
      preferences: FakePreferencesService(),
    );

    _expectFlags(boot.dependencies.flags, on: false);
  });

  test('flags are all off when ENV_NAME is missing', () async {
    final boot = await bootstrapApp(
      config: _invalid,
      preferences: FakePreferencesService(),
    );

    _expectFlags(boot.dependencies.flags, on: false);
  });

  group('dev gallery wiring (S79)', () {
    for (final env in ['local', 'integration', 'prod', 'staging']) {
      test('gallery is enabled only for local, here ENV_NAME=$env', () async {
        final boot = await bootstrapApp(
          config: _config(envName: env),
          preferences: FakePreferencesService(),
          initializeSupabase: _InitRecorder().call,
        );

        expect(boot.enableDevGallery, env == 'local');
        expect(isDevGalleryEnabled(_config(envName: env)), env == 'local');
      });
    }

    test('gallery is off when ENV_NAME is missing', () async {
      final boot = await bootstrapApp(
        config: _invalid,
        preferences: FakePreferencesService(),
      );

      expect(boot.enableDevGallery, isFalse);
    });
  });

  test('valid config initialises Supabase once and exposes it', () async {
    final recorder = _InitRecorder();

    final boot = await bootstrapApp(
      config: _config(),
      preferences: FakePreferencesService(),
      initializeSupabase: recorder.call,
    );

    expect(recorder.calls, 1);
    expect(boot.supabase, isNotNull);
  });

  test('invalid config skips Supabase entirely', () async {
    final recorder = _InitRecorder();

    final boot = await bootstrapApp(
      config: _invalid,
      preferences: FakePreferencesService(),
      initializeSupabase: recorder.call,
    );

    expect(recorder.calls, 0);
    expect(boot.supabase, isNull);
  });
}
