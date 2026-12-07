import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_config.dart';

/// Owns the app's single [SupabaseClient]. Everything else receives the provider or the client by constructor.
///
/// The only class that reads `Supabase.instance`. Tests pass a fake client to the constructor.
class SupabaseProvider {
  /// Wraps an initialised client. When [client] is null, `Supabase.instance.client` is used.
  SupabaseProvider({this._client});

  final SupabaseClient? _client;

  SupabaseClient get client => _client ?? Supabase.instance.client;

  /// Initialises supabase_flutter from a validated [config] and returns a provider.
  /// Call only when `AppConfig.validate()` is empty.
  static Future<SupabaseProvider> initialize(AppConfig config) async {
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabaseAnonKey,
    );
    return SupabaseProvider();
  }
}
