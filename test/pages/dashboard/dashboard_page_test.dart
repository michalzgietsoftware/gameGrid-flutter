import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/components/test_id.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/pages/dashboard/dashboard_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

const _lifecycleOn = FeatureFlags.allOn();
const _lifecycleOff = FeatureFlags(
  registerAccount: true,
  deleteLeague: true,
  lifecycle: false,
  detailPages: true,
);

League _league(String id, LeagueStatus status, {String userId = 'user-1'}) {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: id,
    userId: userId,
    name: 'League $id',
    seasonName: 'Season 2027',
    status: status,
    startDate: DateTime.utc(2027, 3, 1, 18),
    isPublic: false,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

FakeLeagueService _fake() => FakeLeagueService(
  leagues: [
    _league('p1', LeagueStatus.planned),
    _league('p2', LeagueStatus.planned),
    _league('s1', LeagueStatus.started),
    _league('f1', LeagueStatus.finished),
    _league('other', LeagueStatus.planned, userId: 'user-2'),
  ],
);

Future<GoRouter> _pump(
  WidgetTester tester, {
  required FakeLeagueService leagues,
  FeatureFlags flags = _lifecycleOn,
  Locale locale = const Locale('en'),
  FakeAccountRoleService? accountRoles,
}) {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: flags,
    buildInfo: const BuildInfo(version: 'v0.3.0', envName: 'local'),
    leagues: leagues,
    accountRoles: accountRoles,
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
      GoRoute(
        path: Routes.league,
        builder: (context, state) => Scaffold(
          body: Text('league page ${state.pathParameters['leagueId']}'),
        ),
      ),
    ],
  );
}

Finder _card(String id) =>
    find.ancestor(of: find.text('League $id'), matching: find.byType(InkWell));

void main() {
  setUpAll(loadBundledRoboto);

  group('create league needs the organizer role (S138)', () {
    final createButton = find.byWidgetPredicate(
      (w) => w is TestId && w.id == 'create-league-button',
    );

    testWidgets('with the organizer role the app bar has the create action', (
      tester,
    ) async {
      await _pump(
        tester,
        leagues: _fake(),
        accountRoles: FakeAccountRoleService(roles: {AccountRole.organizer}),
      );
      await tester.pumpAndSettle();
      expect(createButton, findsOneWidget);
    });

    testWidgets('without it there is no create action in the app bar', (
      tester,
    ) async {
      await _pump(
        tester,
        leagues: _fake(),
        accountRoles: FakeAccountRoleService(roles: {AccountRole.teamOwner}),
      );
      await tester.pumpAndSettle();
      expect(createButton, findsNothing);
    });

    testWidgets('without it the empty state has no create action', (
      tester,
    ) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(),
        accountRoles: FakeAccountRoleService(),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppLocalizationsEn().dashboardEmptyCta), findsNothing);
      expect(createButton, findsNothing);
    });

    testWidgets(
      'with the organizer role the empty state offers the create action',
      (tester) async {
        await _pump(
          tester,
          leagues: FakeLeagueService(),
          accountRoles: FakeAccountRoleService(roles: {AccountRole.organizer}),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(AppLocalizationsEn().dashboardEmptyCta),
          findsOneWidget,
        );
      },
    );

    testWidgets('roles that never load keep the create action hidden', (
      tester,
    ) async {
      await _pump(
        tester,
        leagues: _fake(),
        accountRoles: FakeAccountRoleService(roles: {AccountRole.organizer})
          ..error = const Network(),
      );
      await tester.pumpAndSettle();
      expect(createButton, findsNothing);
    });
  });

  group('sections', () {
    testWidgets(
      'lifecycle on: three titled sections with counts, empty one left out',
      (tester) async {
        // Tall enough for the lazy list to build the third section.
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await _pump(tester, leagues: _fake());
        await tester.pumpAndSettle();

        expect(find.text('Planned Leagues (2)'), findsOneWidget);
        expect(find.text('Active Leagues (1)'), findsOneWidget);
        expect(find.text('Finished Leagues (1)'), findsOneWidget);
        expect(find.text('League other'), findsNothing);
      },
    );

    testWidgets('lifecycle on: a status without leagues has no section', (
      tester,
    ) async {
      final fake = FakeLeagueService(
        leagues: [_league('p1', LeagueStatus.planned)],
      );
      await _pump(tester, leagues: fake);
      await tester.pumpAndSettle();

      expect(find.text('Planned Leagues (1)'), findsOneWidget);
      expect(find.textContaining('Active Leagues'), findsNothing);
      expect(find.textContaining('Finished Leagues'), findsNothing);
    });

    testWidgets('lifecycle off: one flat list, no section titles, no badges', (
      tester,
    ) async {
      await _pump(tester, leagues: _fake(), flags: _lifecycleOff);
      await tester.pumpAndSettle();

      expect(find.textContaining('Leagues ('), findsNothing);
      expect(find.text('PLANNED'), findsNothing);
      expect(find.textContaining('Starts:'), findsNothing);
      for (final id in ['p1', 'p2', 's1', 'f1']) {
        expect(find.text('League $id'), findsOneWidget);
      }
    });

    testWidgets('lifecycle on: cards show badge and start date', (
      tester,
    ) async {
      // S87: the visibility badge and switch make the cards and the owner header taller; a taller
      // view keeps the items this test taps or counts on screen.
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _pump(tester, leagues: _fake());
      await tester.pumpAndSettle();

      expect(find.text('PLANNED'), findsNWidgets(2));
      expect(find.text('STARTED'), findsOneWidget);
      expect(find.text('FINISHED'), findsOneWidget);
      expect(find.textContaining('Starts:'), findsNWidgets(4));
      expect(find.text('Season 2027'), findsNWidgets(4));
    });

    testWidgets('Polish: section titles and badges in Polish', (tester) async {
      // S87: the visibility badge and switch make the cards and the owner header taller; a taller
      // view keeps the items this test taps or counts on screen.
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _pump(tester, leagues: _fake(), locale: const Locale('pl'));
      await tester.pumpAndSettle();

      expect(find.text('Planowane ligi (2)'), findsOneWidget);
      expect(find.text('Trwające ligi (1)'), findsOneWidget);
      expect(find.text('Zakończone ligi (1)'), findsOneWidget);
      expect(find.text('PLANOWANA'), findsNWidgets(2));
      expect(find.textContaining('Start:'), findsNWidgets(4));
    });
  });

  group('states', () {
    testWidgets('no leagues: empty state with enabled create buttons', (
      tester,
    ) async {
      await _pump(tester, leagues: FakeLeagueService());
      await tester.pumpAndSettle();

      expect(find.text('No leagues yet'), findsOneWidget);
      final cta = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Create Your First League'),
      );
      expect(cta.onPressed, isNotNull);
      final header = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Create New League'),
      );
      expect(header.onPressed, isNotNull);
    });

    testWidgets(
      'error on first load shows the message and Retry loads the list',
      (tester) async {
        final fake = _fake()..listMineError = const Network();
        await _pump(tester, leagues: fake);
        await tester.pumpAndSettle();

        expect(
          find.text('Connection error. Check your internet connection.'),
          findsOneWidget,
        );
        expect(find.text('League p1'), findsNothing);

        fake.listMineError = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.text('League p1'), findsOneWidget);
        expect(fake.recorder.countOf('listMine'), 2);
      },
    );
  });

  group('navigation and keyboard', () {
    testWidgets('tapping a card goes to /leagues/<id> through the router', (
      tester,
    ) async {
      final router = await _pump(tester, leagues: _fake());
      await tester.pumpAndSettle();

      await tester.tap(find.text('League s1'));
      await tester.pumpAndSettle();

      expect(currentLocation(router), '/leagues/s1');
      expect(find.text('league page s1'), findsOneWidget);
    });

    testWidgets('Enter on a focused card opens its league', (tester) async {
      // S87: the visibility badge and switch make the cards and the owner header taller; a taller
      // view keeps the items this test taps or counts on screen.
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = await _pump(tester, leagues: _fake());
      await tester.pumpAndSettle();

      final focus = Focus.of(tester.element(find.text('League f1')));
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(currentLocation(router), '/leagues/f1');
    });

    testWidgets('Space on a focused card opens its league', (tester) async {
      final router = await _pump(tester, leagues: _fake());
      await tester.pumpAndSettle();

      final focus = Focus.of(tester.element(find.text('League p2')));
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();

      expect(currentLocation(router), '/leagues/p2');
    });

    testWidgets('each card is a single tappable target', (tester) async {
      await _pump(tester, leagues: _fake());
      await tester.pumpAndSettle();

      expect(_card('p1'), findsOneWidget);
      expect(_card('s1'), findsOneWidget);
    });
  });

  group('create league (S20)', () {
    testWidgets('the header button opens the form', (tester) async {
      await _pump(tester, leagues: _fake());
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Create New League'));
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(FilledButton, 'Create League'),
        findsOneWidget,
      );
    });

    testWidgets('the empty state CTA opens the form', (tester) async {
      await _pump(tester, leagues: FakeLeagueService());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create Your First League'));
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(FilledButton, 'Create League'),
        findsOneWidget,
      );
    });

    testWidgets(
      'a created league appears in the list and a success snackbar shows',
      (tester) async {
        final fake = FakeLeagueService();
        await _pump(tester, leagues: fake);
        await tester.pumpAndSettle();
        expect(find.text('Winter Cup'), findsNothing);

        await tester.tap(find.text('Create Your First League'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'League Name'),
          'Winter Cup',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Season Name'),
          '2027',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Create League'));
        await tester.pumpAndSettle();

        expect(find.byType(BottomSheet), findsNothing);
        expect(fake.recorder.countOf('create'), 1);
        expect(fake.recorder.countOf('listMine'), 2);
        expect(find.text('Winter Cup'), findsOneWidget);
        expect(find.text('League created'), findsOneWidget);
      },
    );
  });

  group('layout', () {
    for (final width in [320.0, 1000.0]) {
      testWidgets('no overflow at ${width.toInt()} dp', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await _pump(tester, leagues: _fake(), locale: const Locale('pl'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      });
    }
  });
}
