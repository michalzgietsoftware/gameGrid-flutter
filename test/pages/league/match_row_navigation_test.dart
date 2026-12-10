import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/pages/league/match_row.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_preferences_service.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

/// S48 slice B regression: the match arrow of a schedule row must change the browser location to
/// `/matches/<id>` (the e2e test reads the match id from the URL). With `context.push` the page showed
/// the match while the location stayed on `/leagues/<id>`.
Match _match() => Match(
  id: 'm-1',
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: MatchStatus.scheduled,
  homeTeam: const MatchTeam(id: 't-1', name: 'Red Hawks'),
  awayTeam: const MatchTeam(id: 't-2', name: 'Blue Foxes'),
);

void main() {
  testWidgets('the match arrow moves the location to /matches/<id>', (
    tester,
  ) async {
    final router = await pumpTestRouter(
      tester,
      deps: fakeDependencies(
        preferences: FakePreferencesService(),
        flags: const FeatureFlags(
          registerAccount: true,
          deleteLeague: true,
          lifecycle: true,
          detailPages: true,
        ),
        buildInfo: const BuildInfo(version: 'v1', envName: 'local'),
      ),
      location: '/leagues/l-1',
      routes: [
        GoRoute(
          path: '/leagues/:leagueId',
          builder: (context, state) => Scaffold(
            body: ListView(children: [MatchRow(match: _match())]),
          ),
        ),
        labelledRoute('/matches/:matchId', 'match page'),
      ],
    );

    await tester.tap(find.byIcon(Icons.arrow_forward));
    await tester.pumpAndSettle();

    expect(currentLocation(router), '/matches/m-1');
    expect(find.text('match page'), findsOneWidget);
  });
}
