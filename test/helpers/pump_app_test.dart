import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/services/preferences_service.dart';
import 'package:game_grid/domain/build_info.dart';

import 'pump_app.dart';
import 'test_dependencies.dart';

class _NoopPreferences implements PreferencesService {
  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<void> setString(String key, String value) async {}

  @override
  Future<void> remove(String key) async {}
}

AppDependencies? _seen;

class _Probe extends StatelessWidget {
  const _Probe();

  @override
  Widget build(BuildContext context) {
    _seen = Dependencies.of(context);
    return Text(AppLocalizations.of(context).placeholderWelcome);
  }
}

void main() {
  final deps = fakeDependencies(
    preferences: _NoopPreferences(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
  );

  setUp(() => _seen = null);

  testWidgets('renders English strings and exposes the injected deps', (
    tester,
  ) async {
    await pumpApp(tester, const _Probe(), deps: deps);

    expect(find.text('League admin for amateur volleyball'), findsOneWidget);
    expect(_seen, same(deps));
  });

  testWidgets('renders Polish strings when the locale is pl', (tester) async {
    await pumpApp(
      tester,
      const _Probe(),
      deps: deps,
      locale: const Locale('pl'),
    );

    expect(find.text('Panel ligi dla amatorskiej siatkówki'), findsOneWidget);
  });
}
