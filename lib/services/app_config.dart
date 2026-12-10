import '../domain/app_env.dart';

/// Build-time configuration read from `--dart-define` (or `--dart-define-from-file`).
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    required this.siteUrl,
    required this.envName,
    this.appVersion = 'unknown',
  });

  /// Reads `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SITE_URL` and `ENV_NAME` from the compile-time environment.
  factory AppConfig.fromEnvironment() => const AppConfig(
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    supabaseAnonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
    siteUrl: String.fromEnvironment('SITE_URL'),
    envName: String.fromEnvironment('ENV_NAME'),
    appVersion: String.fromEnvironment('APP_VERSION', defaultValue: 'unknown'),
  );

  /// Placeholder used in `.env.example` for values the owner has not provided yet.
  static const String todoPlaceholder = 'TODO';

  final String supabaseUrl;
  final String supabaseAnonKey;

  /// Public site URL; the single source for auth redirect values (`emailRedirectTo`, `redirectTo`).
  final String siteUrl;

  /// Raw `ENV_NAME` value. Use [env] for the parsed form.
  final String envName;

  /// Optional `APP_VERSION` define from `scripts/version.sh` (`git describe`); `unknown` when absent.
  /// Not part of [validate]: a build without it is still valid.
  final String appVersion;

  /// Parsed [envName], or null when it is missing or not one of [AppEnv].
  AppEnv? get env => AppEnv.values.asNameMap()[envName];

  /// True only when both Supabase values are set and neither is empty or the `TODO` placeholder.
  bool get isSupabaseConfigured =>
      _isReal(supabaseUrl) && _isReal(supabaseAnonKey);

  /// Names of the defines that are missing or invalid (for example `SITE_URL`).
  /// Empty when the whole configuration is usable. The names are identifiers, not user copy.
  List<String> validate() {
    return [
      if (!_isHttpUrl(supabaseUrl)) 'SUPABASE_URL',
      if (!_isReal(supabaseAnonKey)) 'SUPABASE_ANON_KEY',
      if (env == null) 'ENV_NAME',
      if (!_isHttpUrl(siteUrl)) 'SITE_URL',
    ];
  }

  static bool _isReal(String v) => v.isNotEmpty && v != todoPlaceholder;

  static bool _isHttpUrl(String v) {
    if (!_isReal(v)) return false;
    final uri = Uri.tryParse(v);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }
}
