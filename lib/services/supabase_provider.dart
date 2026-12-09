import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/app_error.dart';
import 'app_config.dart';
import 'timed_http_client.dart';

/// Owns the app's single [SupabaseClient]. Everything else receives the provider or the client by constructor.
///
/// The only class that reads `Supabase.instance`. Tests pass a fake client to the constructor.
///
/// [report] is the single exit of the services' errors: an [Unauthenticated] result is passed to
/// [onUnauthenticated] (S52: the session controller ends the session), a [Network] result to
/// [onNetworkFailure] (the connectivity controller probes at once). Every error is returned as is.
class SupabaseProvider {
  /// Wraps an initialised client. When [client] is null, `Supabase.instance.client` is used.
  SupabaseProvider({this._client, this.onUnauthenticated});

  final SupabaseClient? _client;

  /// Called once per [Unauthenticated] error from any service (S52). Null in tests and before the
  /// session exists; `bootstrapApp` wires it to `SessionController.expire`.
  void Function()? onUnauthenticated;

  /// Called once per [Network] error from any service (S52). Null in tests; `bootstrapApp` wires it
  /// to `ConnectivityController.onNetworkFailure`.
  void Function()? onNetworkFailure;

  SupabaseClient get client => _client ?? Supabase.instance.client;

  /// Returns [error] after telling the hooks about it. [endsSession] false skips [onUnauthenticated]:
  /// a form that handles Unauthenticated itself (the update password page, S15) passes it.
  AppError report(AppError error, {bool endsSession = true}) {
    if (endsSession && error is Unauthenticated) onUnauthenticated?.call();
    if (error is Network) onNetworkFailure?.call();
    return error;
  }

  /// Initialises supabase_flutter from a validated [config] and returns a provider.
  /// Call only when `AppConfig.validate()` is empty. Every request goes through [TimedHttpClient]
  /// (S52), so no service call waits longer than `requestTimeout`.
  static Future<SupabaseProvider> initialize(AppConfig config) async {
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabaseAnonKey,
      httpClient: TimedHttpClient(http.Client()),
    );
    return SupabaseProvider();
  }
}
