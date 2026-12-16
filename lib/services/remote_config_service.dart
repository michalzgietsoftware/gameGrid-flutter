/// Tunable values stored in the `app_config` table and edited by the operator (S91).
///
/// Implemented by `supabase/supabase_remote_config_service.dart`; tests use
/// `test/fakes/fake_remote_config_service.dart`. The database enforces the same values (see
/// `app_config_int` in migration `20261216110000_app_config.sql`); the app only shows them.
abstract class RemoteConfigService {
  /// Integer value of [key], or [fallback] when the key is missing, not an integer or the read fails.
  /// Never throws; the first call loads all client-visible values, later calls use the cache.
  Future<int> getInt(String key, {required int fallback});

  /// Drops the cache (used after sign-in/out).
  void invalidate();
}

/// Keys of the `app_config` rows the app reads, with the defaults the database seeds.
abstract final class RemoteConfigKeys {
  static const maxTeamsPerManager = 'max_teams_per_manager';
  static const maxTeamsPerManagerDefault = 3;
  static const minorAgeThreshold = 'minor_age_threshold';
  static const minorAgeThresholdDefault = 15;
}
