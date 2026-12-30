import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/set_scores.dart';
import 'package:game_grid/pages/league/match_row.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/test_dependencies.dart';

/// A match at a local wall-clock time (Monday 7 December 2026, 10:30 local), so the expected text does
/// not depend on the machine's timezone.
Match _match({
  MatchStatus status = MatchStatus.scheduled,
  int? homeScore,
  int? awayScore,
  SetScores? setScores,
  String home = 'Red Hawks',
  String away = 'Blue Foxes',
  String? homeLogo,
}) => Match(
  id: 'm-1',
  scheduledAt: DateTime(2026, 12, 7, 10, 30).toUtc(),
  status: status,
  homeTeam: MatchTeam(id: 't-1', name: home, logoUrl: homeLogo),
  awayTeam: MatchTeam(
    id: 't-2',
    name: away,
    logoUrl: 'https://cdn.example/fox.png',
  ),
  homeScore: homeScore,
  awayScore: awayScore,
  setScores: setScores,
);

const _threeSets = SetScores(
  sets: [
    SetScore(home: 25, away: 20),
    SetScore(home: 18, away: 25),
    SetScore(home: 25, away: 18),
  ],
);

Future<void> _pumpRow(
  WidgetTester tester,
  Match match, {
  Locale locale = const Locale('en'),
}) => pumpApp(
  tester,
  Scaffold(
    body: ListView(children: [MatchRow(match: match)]),
  ),
  deps: testAppDependencies(),
  locale: locale,
);

void main() {
  setUpAll(loadBundledRoboto);

  group('scheduled match', () {
    testWidgets('shows vs, both teams and the Planned pill', (tester) async {
      await _pumpRow(tester, _match());

      expect(find.text('vs'), findsOneWidget);
      expect(find.text('Red Hawks'), findsOneWidget);
      expect(find.text('Blue Foxes'), findsOneWidget);
      expect(find.text('Planned'), findsOneWidget);
      expect(find.text('Finished'), findsNothing);
    });

    testWidgets('a scheduled match with a stray score still shows vs', (
      tester,
    ) async {
      await _pumpRow(tester, _match(homeScore: 1, awayScore: 0));

      expect(find.text('vs'), findsOneWidget);
      expect(find.text('1:0'), findsNothing);
    });

    testWidgets('shows the date and the time in English', (tester) async {
      await _pumpRow(tester, _match());

      expect(find.text('Mon, Dec 7, 2026, 10:30'), findsOneWidget);
    });

    testWidgets(
      'shows the date and the time in Polish, from the active locale',
      (tester) async {
        await _pumpRow(tester, _match(), locale: const Locale('pl'));

        expect(find.text('pon., 7 gru 2026, 10:30'), findsOneWidget);
        expect(find.text('Zaplanowany'), findsOneWidget);
        expect(find.text('vs'), findsOneWidget);
      },
    );
  });

  group('finished match', () {
    testWidgets('shows H:A, the set list and the Finished pill', (
      tester,
    ) async {
      await _pumpRow(
        tester,
        _match(
          status: MatchStatus.finished,
          homeScore: 2,
          awayScore: 1,
          setScores: _threeSets,
        ),
      );

      expect(find.text('2:1'), findsOneWidget);
      expect(find.text('25:20, 18:25, 25:18'), findsOneWidget);
      expect(find.text('Finished'), findsOneWidget);
      expect(find.text('vs'), findsNothing);
    });

    testWidgets('without set scores there is no set list', (tester) async {
      await _pumpRow(
        tester,
        _match(status: MatchStatus.finished, homeScore: 2, awayScore: 0),
      );

      expect(find.text('2:0'), findsOneWidget);
      expect(find.textContaining(':0,'), findsNothing);
      expect(find.text('Finished'), findsOneWidget);
    });
  });

  testWidgets('team logos are shown next to the names', (tester) async {
    await _pumpRow(tester, _match(homeLogo: 'https://cdn.example/hawk.png'));

    expect(find.byType(Image), findsNWidgets(2));
    expect(find.bySemanticsLabel('Team logo'), findsNWidgets(2));
  });

  group('narrow screens (320 dp)', () {
    const long = 'Gdańskie Wiewiórki Volleyball Club Academy Junior Team';

    for (final locale in [const Locale('en'), const Locale('pl')]) {
      testWidgets('long team names and sets fit in ${locale.languageCode}', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await _pumpRow(
          tester,
          _match(
            status: MatchStatus.finished,
            homeScore: 3,
            awayScore: 2,
            setScores: const SetScores(
              sets: [
                SetScore(home: 25, away: 20),
                SetScore(home: 18, away: 25),
                SetScore(home: 25, away: 18),
                SetScore(home: 20, away: 25),
                SetScore(home: 15, away: 11),
              ],
            ),
            home: long,
            away: long,
          ),
          locale: locale,
        );

        expect(tester.takeException(), isNull);
        expect(find.text(long), findsNWidgets(2));
      });
    }
  });

  group('result tap (S36)', () {
    testWidgets('a tappable scheduled row is a button labelled Add result', (
      tester,
    ) async {
      var taps = 0;
      await pumpApp(
        tester,
        Scaffold(
          body: ListView(
            children: [MatchRow(match: _match(), onTap: () => taps++)],
          ),
        ),
        deps: testAppDependencies(),
      );

      expect(find.bySemanticsLabel(RegExp('Add result')), findsOneWidget);
      await tester.tap(find.text('Red Hawks'));
      expect(taps, 1);
    });

    testWidgets('a finished row is labelled Edit result', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: ListView(
            children: [
              MatchRow(
                match: _match(
                  status: MatchStatus.finished,
                  homeScore: 2,
                  awayScore: 1,
                  setScores: _threeSets,
                ),
                onTap: () {},
              ),
            ],
          ),
        ),
        deps: testAppDependencies(),
      );

      expect(find.bySemanticsLabel(RegExp('Edit result')), findsOneWidget);
    });

    testWidgets('a row without onTap has no button and no result label', (
      tester,
    ) async {
      await _pumpRow(tester, _match());

      expect(find.bySemanticsLabel(RegExp('Add result')), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Edit result')), findsNothing);
    });
  });

  group('labelled result action (S166)', () {
    Future<void> pumpWide(
      WidgetTester tester,
      Match match, {
      double width = 1100,
      required void Function() onTap,
    }) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(
        tester,
        Scaffold(
          body: ListView(
            children: [MatchRow(match: match, onTap: onTap)],
          ),
        ),
        deps: testAppDependencies(),
      );
    }

    testWidgets('a wide row shows Add result as a text button that taps', (
      tester,
    ) async {
      var taps = 0;
      await pumpWide(tester, _match(), onTap: () => taps++);

      expect(find.widgetWithText(TextButton, 'Add result'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Add result'));
      expect(taps, 1);
    });

    testWidgets('a finished wide row shows Edit result', (tester) async {
      await pumpWide(
        tester,
        _match(
          status: MatchStatus.finished,
          homeScore: 2,
          awayScore: 1,
          setScores: _threeSets,
        ),
        onTap: () {},
      );

      expect(find.widgetWithText(TextButton, 'Edit result'), findsOneWidget);
      expect(find.text('Add result'), findsNothing);
    });

    testWidgets('a narrow row keeps the icon without the label text', (
      tester,
    ) async {
      await pumpWide(tester, _match(), width: 400, onTap: () {});

      expect(find.byType(TextButton), findsNothing);
      expect(find.text('Add result'), findsNothing);
      expect(find.byIcon(Icons.add), findsOneWidget);
    });

    testWidgets('the referee icon and the arrow stay next to the label', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1100, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(
        tester,
        Scaffold(
          body: ListView(
            children: [
              MatchRow(match: _match(), onTap: () {}, onReferee: () {}),
            ],
          ),
        ),
        deps: testAppDependencies(),
      );

      expect(find.byTooltip('Assign referee'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
      expect(find.text('Add result'), findsOneWidget);
    });
  });

  group('match page arrow (S43)', () {
    testWidgets('shown when detailPages is on, labelled with the match', (
      tester,
    ) async {
      await _pumpRow(tester, _match());

      expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
      expect(find.byTooltip('Match: Red Hawks vs Blue Foxes'), findsOneWidget);
    });

    testWidgets('hidden when detailPages is off', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: ListView(children: [MatchRow(match: _match())]),
        ),
        deps: fakeDependencies(
          preferences: FakePreferencesService(),
          flags: const FeatureFlags(
            registerAccount: true,
            deleteLeague: true,
            lifecycle: true,
            detailPages: false,
          ),
          buildInfo: const BuildInfo(version: 'v1', envName: 'local'),
        ),
      );

      expect(find.byIcon(Icons.arrow_forward), findsNothing);
    });

    testWidgets(
      'read-only row shows the match link even when detailPages is off (S45)',
      (tester) async {
        await pumpApp(
          tester,
          Scaffold(
            body: ListView(
              children: [MatchRow(match: _match(), readOnly: true)],
            ),
          ),
          deps: fakeDependencies(
            preferences: FakePreferencesService(),
            flags: const FeatureFlags(
              registerAccount: true,
              deleteLeague: true,
              lifecycle: true,
              detailPages: false,
            ),
            buildInfo: const BuildInfo(version: 'v1', envName: 'local'),
          ),
        );

        expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
        expect(find.bySemanticsLabel('Add result'), findsNothing);
        expect(find.bySemanticsLabel('Edit result'), findsNothing);
      },
    );
  });

  testWidgets(
    'awaiting approval badge shows for a pending result and fits at 320 dp and text scale 2',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();

      await pumpApp(
        tester,
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: ListView(
              children: [MatchRow(match: _match(), awaitingApproval: true)],
            ),
          ),
        ),
        deps: testAppDependencies(),
      );

      expect(find.text('Awaiting approval'), findsOneWidget);
      expect(tester.takeException(), isNull);
      handle.dispose();
    },
  );

  testWidgets('no awaiting badge without a pending result', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: ListView(children: [MatchRow(match: _match())]),
      ),
      deps: testAppDependencies(),
    );

    expect(find.text('Awaiting approval'), findsNothing);
  });
}
