import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/status_badge.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/models/league.dart';

import '../fakes/fake_preferences_service.dart';
import '../helpers/bundled_fonts.dart';
import '../helpers/pump_app.dart';
import '../helpers/test_dependencies.dart';

final _deps = fakeDependencies(
  preferences: FakePreferencesService(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
);

void main() {
  setUpAll(loadBundledRoboto);

  const cases = {
    LeagueStatus.planned: ('PLANNED', 'PLANOWANA'),
    LeagueStatus.started: ('STARTED', 'TRWA'),
    LeagueStatus.finished: ('FINISHED', 'ZAKOŃCZONA'),
  };

  for (final entry in cases.entries) {
    for (final locale in const ['en', 'pl']) {
      testWidgets('${entry.key.name} shows its $locale label', (tester) async {
        final expected = locale == 'en' ? entry.value.$1 : entry.value.$2;
        await pumpApp(
          tester,
          Scaffold(body: Center(child: StatusBadge(entry.key))),
          deps: _deps,
          locale: Locale(locale),
        );

        expect(find.text(expected), findsOneWidget);
        expect(find.bySemanticsLabel(expected), findsOneWidget);
      });
    }
  }
}
