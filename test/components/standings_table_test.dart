import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/standings_table.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/standings/standing_row.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';

import '../helpers/bundled_fonts.dart';

void main() {
  setUpAll(loadBundledRoboto);

  Future<void> pumpTable(
    WidgetTester tester,
    List<StandingRow> rows, {
    Size size = const Size(1200, 900),
    double textScale = 1,
    Brightness brightness = Brightness.light,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: brightness == Brightness.light
            ? AppTheme.light()
            : AppTheme.dark(),
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: StandingsTable(rows: rows)),
      ),
    );
    await tester.pump();
  }

  StandingRow row(
    String id,
    String name, {
    int played = 3,
    int wins = 2,
    int losses = 1,
    int points = 7,
    int setsWon = 6,
    int setsLost = 4,
  }) => StandingRow(
    teamId: id,
    teamName: name,
    played: played,
    wins: wins,
    losses: losses,
    points: points,
    setsWon: setsWon,
    setsLost: setsLost,
  );

  final sample = [
    row('a', 'Aces', played: 3, wins: 3, losses: 0, points: 9, setsWon: 9),
    row('b', 'Blue Bears', points: 6, setsWon: 6, setsLost: 5),
    row('c', 'Cats', points: 3, wins: 1, losses: 2, setsWon: 4, setsLost: 6),
    row('d', 'Dogs', points: 0, wins: 0, losses: 3, setsWon: 0, setsLost: 9),
  ];

  /// Expects no layout error: the first exception of the test would fail it otherwise.
  void expectNoLayoutErrors(WidgetTester tester) {
    expect(tester.takeException(), isNull);
  }

  testWidgets('renders headers, team names and numbers at 320 dp', (
    tester,
  ) async {
    await pumpTable(tester, sample, size: const Size(320, 640));

    expectNoLayoutErrors(tester);
    for (final label in ['#', 'Team', 'M', 'W', 'L', 'SW', 'SL', 'Pts']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Aces'), findsOneWidget);
    expect(find.text('Blue Bears'), findsOneWidget);
    expect(find.text('Pts'), findsOneWidget);
    expect(find.text('9'), findsWidgets);
  });

  testWidgets('Pts is the last column and its values are bold', (tester) async {
    await pumpTable(tester, [
      row('x', 'Xeno', points: 11, setsWon: 5, setsLost: 2),
    ], size: const Size(1200, 900));

    expectNoLayoutErrors(tester);
    final pts = tester.getTopLeft(find.text('Pts'));
    final sl = tester.getTopLeft(find.text('SL'));
    expect(pts.dx, greaterThan(sl.dx));
    expect(
      tester.widget<Text>(find.text('11')).style?.fontWeight,
      FontWeight.bold,
    );
    expect(
      tester.widget<Text>(find.text('5')).style?.fontWeight,
      isNot(FontWeight.bold),
    );
    expect(
      tester.widget<Text>(find.text('Pts')).style?.fontWeight,
      FontWeight.bold,
    );
  });

  testWidgets('no overflow at 320 dp with text scale 2.0', (tester) async {
    await pumpTable(tester, sample, size: const Size(320, 640), textScale: 2);

    expectNoLayoutErrors(tester);
    expect(find.text('Aces'), findsOneWidget);
  });

  testWidgets('renders the plain wide table at 1200 dp', (tester) async {
    await pumpTable(tester, sample, size: const Size(1200, 900));

    expectNoLayoutErrors(tester);
    expect(find.text('Blue Bears'), findsOneWidget);
    expect(find.text('SL'), findsOneWidget);
  });

  testWidgets('header semantics give the full column names', (tester) async {
    await pumpTable(tester, sample, size: const Size(1200, 900));

    for (final name in [
      'Position',
      'Matches',
      'Wins',
      'Losses',
      'Points',
      'Sets won',
      'Sets lost',
    ]) {
      expect(find.bySemanticsLabel(name), findsOneWidget, reason: name);
    }
  });

  testWidgets('header tooltips show the full names', (tester) async {
    await pumpTable(tester, sample, size: const Size(1200, 900));

    final tooltips = tester.widgetList<Tooltip>(find.byType(Tooltip));
    final messages = tooltips.map((t) => t.message).toSet();
    expect(
      messages,
      containsAll(['Matches', 'Wins', 'Losses', 'Points', 'Sets won']),
    );
  });

  testWidgets('a very long team name does not overflow at 320 dp', (
    tester,
  ) async {
    final longName = 'Extremely long team name ' * 4;
    await pumpTable(
      tester,
      [row('x', longName.trim())],
      size: const Size(320, 640),
      textScale: 2,
    );

    expectNoLayoutErrors(tester);
    expect(find.text(longName.trim()), findsOneWidget);
  });

  testWidgets('renders 30 rows with the rank of each row', (tester) async {
    final rows = [for (var i = 1; i <= 30; i++) row('t$i', 'Team $i')];
    await pumpTable(tester, rows, size: const Size(320, 640));

    expectNoLayoutErrors(tester);
    expect(find.text('Team 1'), findsOneWidget);
    expect(find.text('Team 30'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
  });

  testWidgets('renders in dark mode without errors', (tester) async {
    await pumpTable(
      tester,
      sample,
      size: const Size(320, 640),
      brightness: Brightness.dark,
    );

    expectNoLayoutErrors(tester);
    expect(find.text('Dogs'), findsOneWidget);
  });

  testWidgets('renders the Polish headers', (tester) async {
    await pumpTable(
      tester,
      sample,
      size: const Size(1200, 900),
      locale: const Locale('pl'),
    );

    expect(find.text('Drużyna'), findsOneWidget);
    expect(find.text('Pkt'), findsOneWidget);
    expect(find.text('SP'), findsOneWidget);
    expect(find.bySemanticsLabel('Przegrane sety'), findsOneWidget);
  });
}
