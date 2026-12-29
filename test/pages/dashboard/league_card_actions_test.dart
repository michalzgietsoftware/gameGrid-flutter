import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/pages/dashboard/dashboard_page.dart';
import 'package:game_grid/router/routes.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../fakes/fake_supabase_helpers.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

/// S23 card actions on the dashboard: visibility from LeagueRules, dialogs, snackbars, busy state.
/// The page list and sections are covered in dashboard_page_test.dart.

const _allOn = FeatureFlags.allOn();

League _league(String name, LeagueStatus status) {
  final created = DateTime.utc(2026, 1, 1);
  return League(
    id: name,
    userId: 'user-1',
    name: 'League $name',
    seasonName: 'Season 2027',
    status: status,
    startDate: DateTime.utc(2027, 3, 1, 18),
    isPublic: false,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

/// [FakeLeagueService] whose delete and archive wait for [gate] when one is set.
class _GatedLeagueService extends FakeLeagueService {
  Completer<Result<void>>? gate;

  @override
  Future<Result<void>> delete(String leagueId) {
    final pending = gate;
    if (pending == null) return super.delete(leagueId);
    recorder.record('delete', [leagueId]);
    return pending.future;
  }
}

Future<GoRouter> _pump(
  WidgetTester tester, {
  required FakeLeagueService leagues,
  FeatureFlags flags = _allOn,
  Locale locale = const Locale('en'),
}) {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: flags,
    buildInfo: const BuildInfo(version: 'v0.3.0', envName: 'local'),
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
      GoRoute(
        path: Routes.league,
        builder: (context, state) => Scaffold(
          body: Text('league page ${state.pathParameters['leagueId']}'),
        ),
      ),
    ],
  );
}

Finder _deleteButton() => find.widgetWithIcon(IconButton, Icons.delete_outline);
Finder _archiveButton() =>
    find.widgetWithIcon(IconButton, Icons.archive_outlined);

/// The confirm button inside the open dialog.
Finder _dialogButton(String label) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(FilledButton, label),
);

void main() {
  setUpAll(loadBundledRoboto);

  group('visibility matrix', () {
    for (final status in LeagueStatus.values) {
      for (final lifecycle in [true, false]) {
        for (final deleteLeague in [true, false]) {
          testWidgets(
            'status ${status.value}, lifecycle ${lifecycle ? 'on' : 'off'}, '
            'deleteLeague ${deleteLeague ? 'on' : 'off'}',
            (tester) async {
              final flags = FeatureFlags(
                registerAccount: true,
                deleteLeague: deleteLeague,
                lifecycle: lifecycle,
                detailPages: true,
              );
              await _pump(
                tester,
                leagues: FakeLeagueService(leagues: [_league('a1', status)]),
                flags: flags,
              );
              await tester.pumpAndSettle();

              final showsDelete =
                  status == LeagueStatus.planned && deleteLeague;
              final showsArchive = status != LeagueStatus.planned && lifecycle;
              expect(
                _deleteButton(),
                showsDelete ? findsOneWidget : findsNothing,
              );
              expect(
                _archiveButton(),
                showsArchive ? findsOneWidget : findsNothing,
              );
            },
          );
        }
      }
    }

    testWidgets('buttons have tooltips (semantics labels) in English', (
      tester,
    ) async {
      await _pump(
        tester,
        leagues: FakeLeagueService(
          leagues: [_league('p1', LeagueStatus.planned)],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Delete league'), findsOneWidget);
    });
  });

  group('tap and navigation', () {
    testWidgets('tapping delete opens the dialog and does not navigate', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        leagues: FakeLeagueService(
          leagues: [_league('p1', LeagueStatus.planned)],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(_deleteButton());
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(currentLocation(router), Routes.dashboard);
      expect(find.text('league page p1'), findsNothing);
    });

    testWidgets('tapping archive opens the dialog and does not navigate', (
      tester,
    ) async {
      final router = await _pump(
        tester,
        leagues: FakeLeagueService(
          leagues: [_league('s1', LeagueStatus.started)],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(_archiveButton());
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(currentLocation(router), Routes.dashboard);
    });

    testWidgets('the card text still navigates to the league', (tester) async {
      final router = await _pump(
        tester,
        leagues: FakeLeagueService(
          leagues: [_league('p1', LeagueStatus.planned)],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('League p1'));
      await tester.pumpAndSettle();

      expect(currentLocation(router), Routes.leaguePath('p1'));
    });
  });

  group('delete dialog', () {
    testWidgets('confirm deletes, shows the success snackbar and refreshes', (
      tester,
    ) async {
      final leagues = FakeLeagueService(
        leagues: [
          _league('p1', LeagueStatus.planned),
          _league('p2', LeagueStatus.planned),
        ],
      );
      await _pump(tester, leagues: leagues);
      await tester.pumpAndSettle();

      await tester.tap(_deleteButton().first);
      await tester.pumpAndSettle();
      expect(find.text('Delete league'), findsOneWidget);
      expect(
        find.text(
          'Are you sure you want to delete league "League p1"?\n\n'
          'All associated data (teams, matches, results) will be permanently deleted.',
        ),
        findsOneWidget,
      );
      expect(find.text('This operation cannot be undone.'), findsOneWidget);

      await tester.tap(_dialogButton('Delete'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.text('League "League p1" deleted successfully'),
        findsOneWidget,
      );
      expect(find.text('League p1'), findsNothing);
      expect(find.text('League p2'), findsOneWidget);
      expect(leagues.recorder.countOf('delete'), 1);
      // Two reads before the delete (sections visibility and the list), one refresh after it.
      expect(leagues.recorder.countOf('listMine'), 3);
    });

    testWidgets(
      'failure keeps the dialog open with the inline error and an error snackbar',
      (tester) async {
        final leagues = FakeLeagueService(
          leagues: [_league('p1', LeagueStatus.planned)],
        )..deleteError = const Network();
        await _pump(tester, leagues: leagues);
        await tester.pumpAndSettle();

        await tester.tap(_deleteButton());
        await tester.pumpAndSettle();
        await tester.tap(_dialogButton('Delete'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(
              'Connection error. Check your internet connection.',
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Delete Failed\nConnection error. Check your internet connection.',
          ),
          findsOneWidget,
        );
        expect(
          find.text('League p1'),
          findsOneWidget,
          reason: 'the card stays after a failed delete',
        );
      },
    );

    testWidgets('a Conflict shows the delete lifecycle message', (
      tester,
    ) async {
      final leagues = FakeLeagueService(
        leagues: [_league('p1', LeagueStatus.planned)],
      )..deleteError = const Conflict(ConflictKind.leagueStateForbidsDelete);
      await _pump(tester, leagues: leagues);
      await tester.pumpAndSettle();

      await tester.tap(_deleteButton());
      await tester.pumpAndSettle();
      await tester.tap(_dialogButton('Delete'));
      await tester.pumpAndSettle();

      const message =
          'Cannot delete a STARTED or FINISHED league. Use archive instead to preserve match history.';
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(message),
        ),
        findsOneWidget,
      );
    });

    testWidgets('cancel closes the dialog and deletes nothing', (tester) async {
      final leagues = FakeLeagueService(
        leagues: [_league('p1', LeagueStatus.planned)],
      );
      await _pump(tester, leagues: leagues);
      await tester.pumpAndSettle();

      await tester.tap(_deleteButton());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(leagues.recorder.countOf('delete'), 0);
    });

    testWidgets('confirm and card button are disabled while the request runs', (
      tester,
    ) async {
      final leagues = _GatedLeagueService()
        ..leagues.add(_league('p1', LeagueStatus.planned));
      final gate = Completer<Result<void>>();
      leagues.gate = gate;
      await _pump(tester, leagues: leagues);
      await tester.pumpAndSettle();

      await tester.tap(_deleteButton());
      await tester.pumpAndSettle();
      await tester.tap(_dialogButton('Delete'));
      await tester.pump();

      final confirm = tester.widget<FilledButton>(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      expect(confirm.onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final card = tester.widget<IconButton>(_deleteButton());
      expect(card.onPressed, isNull);

      gate.complete(okVoid());
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('archive dialog', () {
    testWidgets('confirm archives, shows the success snackbar and refreshes', (
      tester,
    ) async {
      final leagues = FakeLeagueService(
        leagues: [_league('s1', LeagueStatus.started)],
      );
      await _pump(tester, leagues: leagues);
      await tester.pumpAndSettle();

      await tester.tap(_archiveButton());
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Archiving hides the league from your dashboard but keeps all teams, matches and results.',
        ),
        findsOneWidget,
      );

      await tester.tap(_dialogButton('Archive'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('League "League s1" archived'), findsOneWidget);
      expect(find.text('League s1'), findsNothing);
      expect(leagues.recorder.countOf('archive'), 1);
    });

    testWidgets(
      'failure keeps the dialog open with the mapped error and no title',
      (tester) async {
        final leagues = FakeLeagueService(
          leagues: [_league('s1', LeagueStatus.started)],
        )..archiveError = const Forbidden();
        await _pump(tester, leagues: leagues);
        await tester.pumpAndSettle();

        await tester.tap(_archiveButton());
        await tester.pumpAndSettle();
        await tester.tap(_dialogButton('Archive'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('You do not have access to this.'),
          ),
          findsOneWidget,
        );
        expect(find.text('You do not have access to this.'), findsWidgets);
      },
    );
  });

  group('Polish', () {
    testWidgets('labels, dialog texts and snackbars in Polish', (tester) async {
      final leagues = FakeLeagueService(
        leagues: [_league('p1', LeagueStatus.planned)],
      );
      await _pump(tester, leagues: leagues, locale: const Locale('pl'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Usuń ligę'), findsOneWidget);
      await tester.tap(find.byTooltip('Usuń ligę'));
      await tester.pumpAndSettle();
      expect(find.text('Usuń ligę'), findsWidgets);
      expect(
        find.text(
          'Czy na pewno usunąć ligę "League p1"?\n\n'
          'Wszystkie powiązane dane (drużyny, mecze, wyniki) zostaną trwale usunięte.',
        ),
        findsOneWidget,
      );
      await tester.tap(_dialogButton('Usuń'));
      await tester.pumpAndSettle();
      expect(find.text('Liga "League p1" została usunięta'), findsOneWidget);
    });
  });

  testWidgets('no overflow at 320 dp with a long name and an action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final long = League(
      id: 'p1',
      userId: 'user-1',
      name: 'A very long league name that keeps going and going for a while',
      seasonName: 'Season 2027/2028 indoor winter series',
      status: LeagueStatus.planned,
      startDate: DateTime.utc(2027, 3, 1, 18),
      isPublic: false,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      version: 1,
    );
    await _pump(tester, leagues: FakeLeagueService(leagues: [long]));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(_deleteButton(), findsOneWidget);
  });
}
