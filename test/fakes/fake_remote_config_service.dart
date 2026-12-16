import 'package:game_grid/services/remote_config_service.dart';

import 'fake_supabase_helpers.dart';

/// In-memory [RemoteConfigService]. [values] holds the scripted values; a key that is missing, not an
/// int or negative answers with the fallback, as the real service does. Calls go through [recorder].
class FakeRemoteConfigService implements RemoteConfigService {
  final CallRecorder recorder = CallRecorder();

  /// Scripted values by key.
  final Map<String, Object?> values = {};

  @override
  Future<int> getInt(String key, {required int fallback}) async {
    recorder.record('getInt', [key, fallback]);
    final value = values[key];
    if (value is int && value >= 0) return value;
    return fallback;
  }

  @override
  void invalidate() => recorder.record('invalidate');
}
