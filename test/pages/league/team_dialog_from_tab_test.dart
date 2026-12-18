import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/team_link_request.dart';
import 'package:game_grid/models/team_profile_suggestion.dart';
import 'package:game_grid/router/app_router.dart';

import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_team_link_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_supabase_helpers.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/team_dialog_helpers.dart';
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

/// Mounts the real route table on the league page's Teams tab.
Future<void> _pump(
  WidgetTester tester,
  FakeTeamService teams, {
  FakeTeamLinkService? links,
}) async {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.4.0', envName: 'local'),
    leagues: FakeLeagueService(leagues: [_league()]),
    teams: teams,
    teamLinks: links,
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
  router.go('/leagues/l1?tab=teams');
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('Add team on the Teams tab opens the dialog and saves a team', (
    tester,
  ) async {
    // S131: the tab gap moves the new card below the default 600 dp view; a taller view keeps it
    // built and on screen (the list is lazy).
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1600);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _pump(tester, FakeTeamService());

    await tester.tap(find.widgetWithText(FilledButton, 'Add team'));
    await tester.pumpAndSettle();
    expect(find.text('Add new team'), findsOneWidget);

    await enter(tester, name: 'Lions');
    await tapSave(tester);

    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Team added successfully!'), findsOneWidget);
    expect(find.text('Lions'), findsOneWidget);
  });

  testWidgets('Edit on a team card opens the prefilled edit form and saves', (
    tester,
  ) async {
    // S87: the visibility badge and switch make the cards and the owner header taller; a taller
    // view keeps the items this test taps or counts on screen.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1600);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fake = FakeTeamService(
      teams: [team('t1', 'Bears', logo: 'https://a.io/bears.png')],
    );
    await _pump(tester, fake);

    await tester.tap(find.widgetWithText(TextButton, 'Edit').first);
    await tester.pumpAndSettle();
    expect(find.text('Edit team'), findsOneWidget);
    expect(find.text('https://a.io/bears.png'), findsOneWidget);

    await enter(tester, name: 'Bulls');
    await tapSave(tester);

    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Team updated successfully!'), findsOneWidget);
    expect(find.text('Bulls'), findsOneWidget);
    expect(find.text('Bears'), findsNothing);
    expect(fake.recorder.countOf('update'), 1);
  });

  testWidgets(
    'Delete on a team card confirms and hard-deletes the team (S28)',
    (tester) async {
      // S87: the visibility badge and switch make the cards and the owner header taller; a taller
      // view keeps the items this test taps or counts on screen.
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fake = FakeTeamService(teams: [team('t1', 'Bears')]);
      await _pump(tester, fake);

      await tester.tap(find.widgetWithText(TextButton, 'Delete').first);
      await tester.pumpAndSettle();
      expect(find.text('Delete team'), findsOneWidget);
      expect(
        find.textContaining('Are you sure you want to delete team "Bears"?'),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Delete'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Team deleted successfully!'), findsOneWidget);
      expect(find.text('Bears'), findsNothing);
      expect(fake.recorder.countOf('delete'), 1);
    },
  );

  testWidgets(
    'a picked suggestion shows its link badge on the card without a reload (S98 fix)',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final recorder = CallRecorder();
      final fake = FakeTeamService(recorder: recorder);
      final links = FakeTeamLinkService(
        suggestions: const [
          TeamProfileSuggestion(id: 'p1', name: 'Lions Club', hasManager: true),
        ],
        teams: fake,
        recorder: recorder,
      );
      await _pump(tester, fake, links: links);

      await tester.tap(find.widgetWithText(FilledButton, 'Add team'));
      await tester.pumpAndSettle();
      await enter(tester, name: 'Lions');
      await tester.pump(const Duration(milliseconds: 310));
      await tester.tap(find.text('Lions Club'));
      await tester.pump();
      await tapSave(tester);

      expect(find.text('Waiting for the team manager'), findsOneWidget);
      expect(find.text('Lions Club'), findsOneWidget);
      final methods = recorder.calls.map((c) => c.method).toList();
      final requestAt = methods.indexOf('requestLink');
      expect(requestAt, greaterThan(methods.indexOf('add')));
      // The team refresh comes first; the league page also reloads its standings after the save.
      expect(methods.sublist(requestAt + 1, requestAt + 3), [
        'list',
        'pendingForLeague',
      ]);
    },
  );

  testWidgets(
    'a team without a manager shows the linked badge at once (S98 fix)',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fake = FakeTeamService();
      final links = FakeTeamLinkService(
        suggestions: const [
          TeamProfileSuggestion(
            id: 'p1',
            name: 'Lions Club',
            hasManager: false,
          ),
        ],
        teams: fake,
      )..nextLinkStatus = TeamLinkStatus.accepted;
      await _pump(tester, fake, links: links);

      await tester.tap(find.widgetWithText(FilledButton, 'Add team'));
      await tester.pumpAndSettle();
      await enter(tester, name: 'Lions');
      await tester.pump(const Duration(milliseconds: 310));
      await tester.tap(find.text('Lions Club'));
      await tester.pump();
      await tapSave(tester);

      expect(find.text('Linked team'), findsOneWidget);
      expect(find.text('Waiting for the team manager'), findsNothing);
    },
  );
}
