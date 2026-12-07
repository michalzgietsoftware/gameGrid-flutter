import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';

import '../fakes/fake_preferences_service.dart';

/// Dependencies for widget tests that mount the whole app tree (as `main.dart` does).
AppDependencies testAppDependencies({
  String version = 'v0.1.2',
  String envName = 'local',
}) => AppDependencies(
  preferences: FakePreferencesService(),
  flags: const FeatureFlags.allOn(),
  buildInfo: BuildInfo(version: version, envName: envName),
);
