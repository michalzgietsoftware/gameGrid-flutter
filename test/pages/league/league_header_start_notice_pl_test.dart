import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/start_readiness.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/pages/league/league_header.dart';

import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// S132 on the league header in Polish: the start readiness notice with the missing items
/// (teams n of 4, schedule missing) and the start date edit action.

final _deps = fakeDependencies(
  preferences: FakePreferencesService(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.8.1', envName: 'local'),
);

League _league() {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: 'league-1',
    userId: 'user-1',
    name: 'Puchar Poniedzialku',
    seasonName: 'Sezon 2026',
    status: LeagueStatus.planned,
    startDate: DateTime.utc(2026, 12, 10, 18),
    isPublic: false,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('the start date edit icon follows the date text', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: LeagueHeader(
          league: _league(),
          showLifecycle: true,
          onEditStartDate: () {},
        ),
      ),
      deps: _deps,
      locale: const Locale('pl'),
    );

    // Measure the painted line, not the layout box: textSize is the box, which spans the row under
    // Expanded. The unwrapped line width ends where the glyphs end.
    final textFinder = find.textContaining('Data startu');
    final textBox = tester.getRect(textFinder);
    final paintedWidth = tester
        .renderObject<RenderParagraph>(textFinder)
        .getMaxIntrinsicWidth(double.infinity);
    final icon = tester.getRect(find.byTooltip('Zmień datę startu'));
    expect(icon.left - (textBox.left + paintedWidth), lessThan(16));
  });

  testWidgets('renders the waiting notice and the edit action in Polish', (
    tester,
  ) async {
    var edited = false;
    await pumpApp(
      tester,
      Scaffold(
        body: LeagueHeader(
          league: _league(),
          showLifecycle: true,
          onEditStartDate: () => edited = true,
          startReadiness: const StartReadiness(
            planned: true,
            teamCount: 2,
            hasSchedule: false,
            startDateReached: true,
          ),
        ),
      ),
      deps: _deps,
      locale: const Locale('pl'),
    );

    expect(
      find.text(
        'Nadeszła data startu. Liga wystartuje, gdy będzie miała co najmniej 4 drużyny i terminarz.',
      ),
      findsOneWidget,
    );
    expect(find.text('Drużyny: 2 z 4'), findsOneWidget);
    expect(find.text('Terminarz: brak'), findsOneWidget);
    expect(find.byTooltip('Zmień datę startu'), findsOneWidget);

    await tester.tap(find.byTooltip('Zmień datę startu'));
    expect(edited, isTrue);
  });
}
