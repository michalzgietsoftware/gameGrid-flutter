import '../error_mapper.dart';
import '../remote_config_service.dart';
import '../supabase_provider.dart';

/// [RemoteConfigService] on top of PostgREST (`from('app_config')`, S91).
///
/// The first call reads the client-visible rows once (RLS `app_config_select_visible`) and keeps them
/// in memory. A failed read is not cached, so the next call retries. Concurrent first calls share one
/// request. [invalidate] drops the cache and makes a read that is still in flight stale.
class SupabaseRemoteConfigService implements RemoteConfigService {
  SupabaseRemoteConfigService({required this.provider});

  final SupabaseProvider provider;

  /// Largest value the database accepts (`app_config_int` returns an int4).
  static const int _maxInt = 2147483647;

  Map<String, Object?>? _values;
  Future<Map<String, Object?>?>? _inFlight;
  int _generation = 0;

  @override
  Future<int> getInt(String key, {required int fallback}) async {
    try {
      final values = await _load();
      if (values == null) return fallback;
      final raw = values[key];
      if (raw is! num || raw < 0 || raw > _maxInt || raw != raw.truncate()) {
        return fallback;
      }
      return raw.toInt();
    } catch (_) {
      return fallback;
    }
  }

  @override
  void invalidate() {
    _generation++;
    _values = null;
    _inFlight = null;
  }

  Future<Map<String, Object?>?> _load() {
    final cached = _values;
    if (cached != null) return Future.value(cached);
    final pending = _inFlight;
    if (pending != null) return pending;
    final load = _fetch();
    _inFlight = load;
    return load;
  }

  /// Returns the rows, or null when the read failed (the error is reported, nothing is cached).
  Future<Map<String, Object?>?> _fetch() async {
    final generation = _generation;
    Map<String, Object?>? values;
    try {
      final rows = await provider.client
          .from('app_config')
          .select('key, value');
      values = {for (final row in rows) row['key'] as String: row['value']};
    } catch (e, st) {
      provider.report(mapError(e, st));
    }
    if (generation == _generation) {
      _inFlight = null;
      _values = values;
    }
    return values;
  }
}
