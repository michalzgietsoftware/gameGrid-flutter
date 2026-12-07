import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/services/preferences_service.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_preferences_service.dart';

/// [AppDependencies] built from fakes: [FakeAuthService] with an unstarted [SessionController] on it.
AppDependencies fakeDependencies({
  required PreferencesService preferences,
  required FeatureFlags flags,
  required BuildInfo buildInfo,
}) {
  final auth = FakeAuthService();
  return AppDependencies(
    preferences: preferences,
    flags: flags,
    buildInfo: buildInfo,
    auth: auth,
    session: SessionController(auth),
  );
}

/// Dependencies for widget tests that mount the whole app tree (as `main.dart` does).
AppDependencies testAppDependencies({
  String version = 'v0.1.2',
  String envName = 'local',
}) => fakeDependencies(
  preferences: FakePreferencesService(),
  flags: const FeatureFlags.allOn(),
  buildInfo: BuildInfo(version: version, envName: envName),
);
