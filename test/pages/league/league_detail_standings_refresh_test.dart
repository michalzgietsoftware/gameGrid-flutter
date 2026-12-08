import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/router/app_router.dart';

import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/test_dependencies.dart';

League _league() => League(
  id: 'l1',
  userId: 'user-1',
  name: 'Summer Cup',
  seasonName: 'Season 2027',
  status: LeagueStatus.planned,
  startDate: DateTime.utc(2027, 3, 1, 12),
  isPublic: false,
  createdAt: DateTime.utc(2026, 1, 1, 12),
  updatedAt: DateTime.utc(2026, 1, 1, 12),
  version: 1,
);

/// Mounts the real route table at [location]; [teams] and [matches] are the fakes to count.
Future<void> _pump(
  WidgetTester tester, {
  required String location,
  required FakeTeamService teams,
  required FakeMatchService matches,
}) async {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.5.0', envName: 'local'),
    leagues: FakeLeagueService(leagues: [_league()]),
    teams: teams,
    matches: matches,
  );
  final router = createRouter();
  await tester.pumpWidget(
    Dependencies(
      dependencies: deps,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  router.go(location);
  await tester.pumpAndSettle();
}

/// The Standings tab of the league page: its fetch on entry (S40).
Finder _tab(String label) => find.widgetWithText(Tab, label);

void main() {
  setUpAll(loadBundledRoboto);

  group('standings fetch on tab entry (S40)', () {
    /// Standings read the FINISHED matches; the schedule reads every match.
    int standingsFetches(FakeMatchService matches) => matches.recorder.calls
        .where(
          (c) =>
              c.method == 'listByLeague' && c.args[1] == MatchStatus.finished,
        )
        .length;

    FakeTeamService teamsFake() => FakeTeamService(
      teams: [Team(id: 'a', leagueId: 'l1', name: 'Aces')],
    );

    testWidgets('Teams -> Standings fetches once more, without a spinner', (
      tester,
    ) async {
      final matches = FakeMatchService();
      await _pump(
        tester,
        location: '/leagues/l1?tab=teams',
        teams: teamsFake(),
        matches: matches,
      );
      // The page loads the standings on mount, whichever tab is shown.
      expect(standingsFetches(matches), 1);

      await tester.tap(_tab('Standings'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpAndSettle();
      expect(standingsFetches(matches), 2);
    });

    testWidgets('starting on ?tab=standings fetches once', (tester) async {
      final matches = FakeMatchService();
      await _pump(
        tester,
        location: '/leagues/l1?tab=standings',
        teams: teamsFake(),
        matches: matches,
      );

      expect(standingsFetches(matches), 1);
    });

    testWidgets(
      'Teams -> Standings -> Teams -> Standings adds one fetch per entry',
      (tester) async {
        final matches = FakeMatchService();
        await _pump(
          tester,
          location: '/leagues/l1?tab=teams',
          teams: teamsFake(),
          matches: matches,
        );

        await tester.tap(_tab('Standings'));
        await tester.pumpAndSettle();
        expect(standingsFetches(matches), 2);

        await tester.tap(_tab('Teams'));
        await tester.pumpAndSettle();
        expect(standingsFetches(matches), 2);

        await tester.tap(_tab('Standings'));
        await tester.pumpAndSettle();
        expect(standingsFetches(matches), 3);
      },
    );

    testWidgets('re-selecting the Standings tab does not fetch', (
      tester,
    ) async {
      final matches = FakeMatchService();
      await _pump(
        tester,
        location: '/leagues/l1?tab=standings',
        teams: teamsFake(),
        matches: matches,
      );

      await tester.tap(_tab('Standings'));
      await tester.pumpAndSettle();

      expect(standingsFetches(matches), 1);
    });
  });
}
