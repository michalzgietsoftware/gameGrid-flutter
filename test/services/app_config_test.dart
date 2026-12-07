import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_env.dart';
import 'package:game_grid/services/app_config.dart';

const _valid = AppConfig(
  supabaseUrl: 'http://127.0.0.1:54321',
  supabaseAnonKey: 'k',
  siteUrl: 'http://localhost:8080',
  envName: 'local',
);

void main() {
  test('configured when both Supabase values are real', () {
    expect(_valid.isSupabaseConfigured, isTrue);
  });

  test('not configured when a Supabase value is empty', () {
    const c = AppConfig(
      supabaseUrl: '',
      supabaseAnonKey: 'k',
      siteUrl: 'http://localhost:8080',
      envName: 'local',
    );
    expect(c.isSupabaseConfigured, isFalse);
  });

  test('not configured when a Supabase value is the TODO placeholder', () {
    const a = AppConfig(
      supabaseUrl: 'TODO',
      supabaseAnonKey: 'k',
      siteUrl: 'http://localhost:8080',
      envName: 'local',
    );
    const b = AppConfig(
      supabaseUrl: 'http://x',
      supabaseAnonKey: 'TODO',
      siteUrl: 'http://localhost:8080',
      envName: 'local',
    );
    expect(a.isSupabaseConfigured, isFalse);
    expect(b.isSupabaseConfigured, isFalse);
  });

  test('validate() is empty for a complete valid config', () {
    expect(_valid.validate(), isEmpty);
  });

  test('validate() reports every missing define', () {
    const c = AppConfig(
      supabaseUrl: '',
      supabaseAnonKey: 'TODO',
      siteUrl: '',
      envName: '',
    );
    expect(c.validate(), [
      'SUPABASE_URL',
      'SUPABASE_ANON_KEY',
      'ENV_NAME',
      'SITE_URL',
    ]);
  });

  test('validate() rejects a URL without http(s) scheme or host', () {
    const badUrl = AppConfig(
      supabaseUrl: 'not a url',
      supabaseAnonKey: 'k',
      siteUrl: 'ftp://example.com',
      envName: 'prod',
    );
    expect(badUrl.validate(), ['SUPABASE_URL', 'SITE_URL']);
  });

  test('validate() rejects an unknown env name', () {
    const c = AppConfig(
      supabaseUrl: 'https://example.supabase.co',
      supabaseAnonKey: 'k',
      siteUrl: 'https://example.com',
      envName: 'staging',
    );
    expect(c.env, isNull);
    expect(c.validate(), ['ENV_NAME']);
  });

  test('env parses the three known names', () {
    AppConfig withEnv(String name) => AppConfig(
      supabaseUrl: 'https://example.supabase.co',
      supabaseAnonKey: 'k',
      siteUrl: 'https://example.com',
      envName: name,
    );
    expect(withEnv('local').env, AppEnv.local);
    expect(withEnv('integration').env, AppEnv.integration);
    expect(withEnv('prod').env, AppEnv.prod);
  });

  test('appVersion defaults to unknown and does not affect validate()', () {
    expect(_valid.appVersion, 'unknown');
    expect(_valid.validate(), isEmpty);
  });

  test('appVersion without the define is unknown (fromEnvironment)', () {
    expect(AppConfig.fromEnvironment().appVersion, 'unknown');
  });

  test('a configured appVersion is kept and validate() stays empty', () {
    const c = AppConfig(
      supabaseUrl: 'http://127.0.0.1:54321',
      supabaseAnonKey: 'k',
      siteUrl: 'http://localhost:8080',
      envName: 'local',
      appVersion: 'v0.1.2',
    );
    expect(c.appVersion, 'v0.1.2');
    expect(c.validate(), isEmpty);
  });
}
