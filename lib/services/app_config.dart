/// Build-time configuration read from `--dart-define`.
class AppConfig {
  const AppConfig({required this.supabaseUrl, required this.supabaseAnonKey});

  /// Reads `SUPABASE_URL` and `SUPABASE_ANON_KEY` from the compile-time environment.
  factory AppConfig.fromEnvironment() => const AppConfig(
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    supabaseAnonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
  );

  /// Placeholder used in `.env.example` for values the owner has not provided yet.
  static const String todoPlaceholder = 'TODO';

  final String supabaseUrl;
  final String supabaseAnonKey;

  /// True only when both values are set and neither is empty or the `TODO` placeholder.
  bool get isSupabaseConfigured =>
      _isReal(supabaseUrl) && _isReal(supabaseAnonKey);

  static bool _isReal(String v) => v.isNotEmpty && v != todoPlaceholder;
}
