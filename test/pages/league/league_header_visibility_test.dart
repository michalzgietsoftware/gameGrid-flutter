import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/pages/league/league_header.dart';

import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// S87 on the league header: the visibility badge always, the owner switch only when a callback is
/// given, and the switch is disabled while a change is in flight.

final _deps = fakeDependencies(
  preferences: FakePreferencesService(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.6.0', envName: 'local'),
);

League _league({required bool isPublic}) {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: 'league-1',
    userId: 'user-1',
    name: 'Monday Cup',
    seasonName: 'Season 2027',
    status: LeagueStatus.planned,
    startDate: DateTime.utc(2027, 3, 1, 18),
    isPublic: isPublic,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets(
    'shows the badge and no switch without a callback (public page)',
    (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: LeagueHeader(
            league: _league(isPublic: true),
            showLifecycle: false,
          ),
        ),
        deps: _deps,
      );

      expect(find.text('Public'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
    },
  );

  testWidgets('the owner switch calls back with the new value', (tester) async {
    bool? requested;
    await pumpApp(
      tester,
      Scaffold(
        body: LeagueHeader(
          league: _league(isPublic: false),
          showLifecycle: false,
          onVisibilityChanged: (value) => requested = value,
        ),
      ),
      deps: _deps,
    );

    expect(find.text('Private'), findsOneWidget);
    expect(find.text('Public league (visible to everyone)'), findsOneWidget);
    expect(
      find.text(
        'Anyone with the link can see standings, schedule and matches.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();

    expect(requested, isTrue);
  });

  testWidgets('the switch is disabled while a change is in flight', (
    tester,
  ) async {
    await pumpApp(
      tester,
      Scaffold(
        body: LeagueHeader(
          league: _league(isPublic: false),
          showLifecycle: false,
          onVisibilityChanged: (_) {},
          visibilityBusy: true,
        ),
      ),
      deps: _deps,
    );

    final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(tile.onChanged, isNull);
  });

  testWidgets('owner header has no overflow at 320 dp, text scale 2', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pumpApp(
      tester,
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 800),
          textScaler: TextScaler.linear(2),
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: LeagueHeader(
              league: _league(isPublic: false),
              showLifecycle: true,
              onVisibilityChanged: (_) {},
            ),
          ),
        ),
      ),
      deps: _deps,
      locale: const Locale('pl'),
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(SwitchListTile), findsOneWidget);
  });
}
