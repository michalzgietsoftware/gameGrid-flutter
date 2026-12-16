import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/league_member.dart';
import 'package:game_grid/models/match.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/router/app_router.dart';

import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_match_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/test_dependencies.dart';

/// S132 on the league page: the start date edit action (role and state aware), the waiting notice
/// (only once teams and matches are loaded), and the edit dialog's conflict and success paths.
const _lifecycleOn = FeatureFlags.allOn();

League _league({
  LeagueStatus status = LeagueStatus.planned,
  DateTime? startDate,
  LeagueRole? myRole,
}) => League(
  id: 'l1',
  userId: 'user-1',
  name: 'Summer Cup',
  seasonName: 'Season 2027',
  status: status,
  startDate: startDate ?? DateTime.utc(2027, 3, 1, 12),
  isPublic: false,
  createdAt: DateTime.utc(2026, 1, 1, 12),
  updatedAt: DateTime.utc(2026, 1, 1, 12),
  version: 1,
  myRole: myRole,
);

List<Team> _teams(int count) => [
  for (var i = 1; i <= count; i++)
    Team(id: 't$i', leagueId: 'l1', name: 'Team $i'),
];

Match _match() => Match(
  id: 'm-1',
  scheduledAt: DateTime.utc(2027, 3, 5, 10),
  status: MatchStatus.scheduled,
  homeTeam: const MatchTeam(id: 't1', name: 'Team 1'),
  awayTeam: const MatchTeam(id: 't2', name: 'Team 2'),
);

const _waitingTitle =
    'Start date reached. The league starts when it has at least 4 teams and a schedule.';

Future<void> _pump(
  WidgetTester tester, {
  required FakeLeagueService leagues,
  FakeTeamService? teams,
  FakeMatchService? matches,
}) async {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: _lifecycleOn,
    buildInfo: const BuildInfo(version: 'v0.8.1', envName: 'local'),
    leagues: leagues,
    teams: teams ?? FakeTeamService(),
    matches: matches ?? FakeMatchService(),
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
  router.go('/leagues/l1');
  await tester.pumpAndSettle();
}

Finder get _editButton => find.byTooltip('Change start date');

void main() {
  setUpAll(loadBundledRoboto);

  group('edit action', () {
    testWidgets('owner of a PLANNED league sees it', (tester) async {
      await _pump(tester, leagues: FakeLeagueService(leagues: [_league()]));

      expect(_editButton, findsOneWidget);
    });

    testWidgets('admin of a PLANNED league sees it', (tester) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(
          userId: 'user-1',
          leagues: [_league(myRole: LeagueRole.admin)],
        ),
      );

      expect(_editButton, findsOneWidget);
    });

    testWidgets('viewer does not see it', (tester) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(
          userId: 'user-1',
          leagues: [_league(myRole: LeagueRole.viewer)],
        ),
      );

      expect(_editButton, findsNothing);
    });

    testWidgets('owner of a STARTED league does not see it', (tester) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(
          leagues: [_league(status: LeagueStatus.started)],
        ),
      );

      expect(_editButton, findsNothing);
    });
  });

  group('edit target', () {
    testWidgets(
      'the 48 dp button opens the dialog near its top and bottom edge',
      (tester) async {
        await _pump(tester, leagues: FakeLeagueService(leagues: [_league()]));
        final button = find.ancestor(
          of: _editButton,
          matching: find.byType(IconButton),
        );
        final rect = tester.getRect(button);
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.width, greaterThanOrEqualTo(48));

        for (final y in [rect.top + 2, rect.bottom - 2]) {
          await tester.tapAt(Offset(rect.center.dx, y));
          await tester.pumpAndSettle();
          expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
          await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
          await tester.pumpAndSettle();
        }
      },
    );
  });

  group('waiting notice', () {
    final past = DateTime.utc(2020, 1, 1, 12);

    testWidgets('shown with no teams and no schedule once loaded', (
      tester,
    ) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(leagues: [_league(startDate: past)]),
      );

      expect(find.text(_waitingTitle), findsOneWidget);
      expect(find.text('Teams: 0 of 4'), findsOneWidget);
      expect(find.text('Schedule: missing'), findsOneWidget);
    });

    testWidgets('counts the loaded teams', (tester) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(leagues: [_league(startDate: past)]),
        teams: FakeTeamService(teams: _teams(3)),
      );

      expect(find.text('Teams: 3 of 4'), findsOneWidget);
    });

    testWidgets('hidden with 4 teams and a schedule', (tester) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(leagues: [_league(startDate: past)]),
        teams: FakeTeamService(teams: _teams(4)),
        matches: FakeMatchService(matches: [_match()]),
      );

      expect(find.text(_waitingTitle), findsNothing);
    });

    testWidgets('hidden while the start date is still ahead', (tester) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(
          leagues: [_league(startDate: DateTime.utc(2099, 1, 1, 12))],
        ),
      );

      expect(find.text(_waitingTitle), findsNothing);
    });
  });

  group('edit dialog', () {
    testWidgets('a refused change shows the conflict inline', (tester) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(leagues: [_league()])
          ..updateStartDateError = const Conflict(
            ConflictKind.leagueStateForbidsStartDateChange,
          ),
      );

      await tester.tap(_editButton);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'The start date can only be changed before the league starts.',
        ),
        findsOneWidget,
      );
      expect(find.text('Change start date'), findsWidgets);
    });

    testWidgets('a saved change closes the dialog and confirms', (
      tester,
    ) async {
      final leagues = FakeLeagueService(leagues: [_league()]);
      await _pump(tester, leagues: leagues);

      await tester.tap(_editButton);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(leagues.recorder.countOf('updateStartDate'), 1);
      expect(find.widgetWithText(FilledButton, 'Save'), findsNothing);
      expect(find.text('Start date saved.'), findsOneWidget);
    });
  });
}
