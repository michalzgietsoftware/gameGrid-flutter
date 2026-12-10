import 'app_env.dart';

/// Compile-time feature switches (port of the legacy `src/features/flags.ts`).
///
/// Selected once per build by [FeatureFlags.forEnv]; there is no remote config and no runtime
/// toggling. An unknown or missing environment name yields every flag off (legacy behaviour).
/// Defaults follow the legacy table, except `lifecycle` and `detailPages`, which are ON in every
/// environment by owner decision (`docs/decisions/0003-feature-flags-default-on.md`).
class FeatureFlags {
  const FeatureFlags({
    required this.registerAccount,
    required this.deleteLeague,
    required this.lifecycle,
    required this.detailPages,
  });

  /// Every flag on. Used for the known environments.
  const FeatureFlags.allOn()
    : registerAccount = true,
      deleteLeague = true,
      lifecycle = true,
      detailPages = true;

  /// Every flag off. Used when the environment is unknown.
  const FeatureFlags.allOff()
    : registerAccount = false,
      deleteLeague = false,
      lifecycle = false,
      detailPages = false;

  /// Flags for [env]. Pass null when `ENV_NAME` is missing or not an [AppEnv]: all flags off.
  factory FeatureFlags.forEnv(AppEnv? env) {
    return switch (env) {
      AppEnv.local ||
      AppEnv.integration ||
      AppEnv.prod => const FeatureFlags.allOn(),
      null => const FeatureFlags.allOff(),
    };
  }

  /// `auth.registerAccount`: the sign-up screen.
  final bool registerAccount;

  /// `league.deleteLeague`: the delete-league action.
  final bool deleteLeague;

  /// `league.lifecycle`: league status badges, dates, and lifecycle-gated team and schedule actions.
  final bool lifecycle;

  /// `match.detailPages`: match detail pages (the public QR target).
  final bool detailPages;
}
