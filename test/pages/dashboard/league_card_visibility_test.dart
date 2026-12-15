import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/league_summary.dart';
import 'package:game_grid/pages/dashboard/league_card.dart';
import 'package:game_grid/pages/dashboard/dashboard_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

/// S87 on the dashboard card: the visibility badge, the public switch in the card footer, the confirm
/// dialog before going public, the success snackbar and the error path that keeps the old value.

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

Future<void> _pump(
  WidgetTester tester, {
  required FakeLeagueService leagues,
  Locale locale = const Locale('en'),
}) {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.6.0', envName: 'local'),
    leagues: leagues,
  );
  return pumpTestRouter(
    tester,
    deps: deps,
    location: Routes.dashboard,
    locale: locale,
    routes: [
      GoRoute(
        path: Routes.dashboard,
        builder: (context, state) => const DashboardPage(),
      ),
    ],
  );
}

bool _switchValue(WidgetTester tester) =>
    tester.widget<Switch>(find.byType(Switch)).value;

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('shows Private badge and an off switch for a private league', (
    tester,
  ) async {
    await _pump(
      tester,
      leagues: FakeLeagueService(leagues: [_league(isPublic: false)]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Private'), findsOneWidget);
    expect(find.text('Public league (visible to everyone)'), findsOneWidget);
    expect(_switchValue(tester), isFalse);
  });

  testWidgets('going public asks first, then calls the service and refreshes', (
    tester,
  ) async {
    final leagues = FakeLeagueService(leagues: [_league(isPublic: false)]);
    await _pump(tester, leagues: leagues);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('Make this league public?'), findsOneWidget);
    expect(leagues.recorder.countOf('setPublic'), 0);

    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await tester.pumpAndSettle();

    expect(leagues.recorder.countOf('setPublic'), 1);
    expect(find.text('League is now public.'), findsOneWidget);
    expect(find.text('Public'), findsOneWidget);
    expect(_switchValue(tester), isTrue);
  });

  testWidgets('going private needs no confirmation', (tester) async {
    final leagues = FakeLeagueService(leagues: [_league(isPublic: true)]);
    await _pump(tester, leagues: leagues);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('Make this league public?'), findsNothing);
    expect(leagues.recorder.countOf('setPublic'), 1);
    expect(find.text('League is now private.'), findsOneWidget);
    expect(find.text('Private'), findsOneWidget);
    expect(_switchValue(tester), isFalse);
  });

  testWidgets('a failed change shows the error and keeps the old value', (
    tester,
  ) async {
    final leagues = FakeLeagueService(leagues: [_league(isPublic: true)])
      ..setPublicError = const Forbidden();
    await _pump(tester, leagues: leagues);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('League is now private.'), findsNothing);
    expect(find.text('Public'), findsOneWidget);
    expect(_switchValue(tester), isTrue);
  });

  testWidgets('a failed confirm keeps the dialog open with the error', (
    tester,
  ) async {
    final leagues = FakeLeagueService(leagues: [_league(isPublic: false)])
      ..setPublicError = const Forbidden();
    await _pump(tester, leagues: leagues);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await tester.pumpAndSettle();

    expect(find.text('Make this league public?'), findsOneWidget);
    expect(find.text('Private'), findsOneWidget);
    expect(_switchValue(tester), isFalse);
  });

  testWidgets(
    'card with switch and actions has no overflow at 320 dp, text scale 2',
    (tester) async {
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
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: LeagueCard(
                league: LeagueSummary(
                  id: 'league-1',
                  name: 'A very long league name for the narrow card layout',
                  seasonName: 'Season 2027',
                  createdAt: DateTime.utc(2026, 1, 1),
                  status: LeagueStatus.planned,
                  startDate: DateTime.utc(2027, 3, 1, 18),
                  isPublic: false,
                  version: 1,
                ),
                showLifecycle: true,
                actions: [
                  IconButton(
                    tooltip: 'Delete',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {},
                  ),
                  IconButton(
                    tooltip: 'Archive',
                    icon: const Icon(Icons.archive_outlined),
                    onPressed: () {},
                  ),
                ],
                onVisibilityChanged: (_) {},
              ),
            ),
          ),
        ),
        deps: _deps,
        locale: const Locale('pl'),
      );

      expect(tester.takeException(), isNull);
      expect(
        find.text('Liga publiczna (widoczna dla wszystkich)'),
        findsOneWidget,
      );
    },
  );
}
