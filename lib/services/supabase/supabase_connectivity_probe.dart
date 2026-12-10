import 'package:http/http.dart' as http;

import '../connectivity_probe.dart';

/// [ConnectivityProbe] that sends one GET to the PostgREST root (S52).
///
/// It does not use the Supabase client: the shared client's `TimedHttpClient` waits 15 s and cannot
/// cancel a single request. Here each probe owns a client that is closed when the probe ends, which
/// aborts a request still in flight. A probe therefore never outlives [timeout], and two probes never
/// overlap on the network.
///
/// Any HTTP answer counts as online, whatever its status (a 401 from the gateway included). Only no
/// answer (timeout, socket or client error) counts as offline.
class SupabaseConnectivityProbe implements ConnectivityProbe {
  SupabaseConnectivityProbe({
    required this.supabaseUrl,
    required this.anonKey,
    this.timeout = const Duration(seconds: 5),
  });

  /// Project URL without the `/rest/v1` suffix, as in `AppConfig.supabaseUrl`.
  final String supabaseUrl;
  final String anonKey;
  final Duration timeout;

  @override
  Future<bool> isOnline() async {
    final client = http.Client();
    try {
      await client
          .get(Uri.parse('$supabaseUrl/rest/v1/'), headers: {'apikey': anonKey})
          .timeout(timeout);
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }
}
