import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/pages/dashboard/create_league_dialog.dart';
import 'package:game_grid/services/league_service.dart';
import 'package:go_router/go_router.dart';

import '../../fakes/fake_league_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_router.dart';
import '../../helpers/test_dependencies.dart';

/// Fixed "now" of the dialog: 7 Dec 2026, local.
final _now = DateTime(2026, 12, 7, 15, 30);

/// [FakeLeagueService] whose [create] waits for [gate] when one is set.
class _GatedLeagueService extends FakeLeagueService {
  Completer<Result<League>>? gate;

  @override
  Future<Result<League>> create(CreateLeagueInput input) {
    final pending = gate;
    if (pending == null) return super.create(input);
    recorder.record('create', [input]);
    return pending.future;
  }
}

/// Holds what the host's `showCreateLeague` call completed with.
class _Opened {
  bool done = false;
  League? league;
}

/// Host page: one button that opens the form with the fixed clock.
class _Host extends StatelessWidget {
  const _Host({required this.opened});

  final _Opened opened;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () async {
            final league = await showCreateLeague(context, now: () => _now);
            opened
              ..done = true
              ..league = league;
          },
          child: const Text('open'),
        ),
      ),
    );
  }
}

Future<void> _pumpHost(
  WidgetTester tester, {
  required FakeLeagueService leagues,
  required _Opened opened,
  Locale locale = const Locale('en'),
}) async {
  final deps = fakeDependencies(
    preferences: FakePreferencesService(),
    flags: const FeatureFlags.allOn(),
    buildInfo: const BuildInfo(version: 'v0.3.0', envName: 'local'),
    leagues: leagues,
  );
  await pumpTestRouter(
    tester,
    deps: deps,
    location: '/host',
    locale: locale,
    routes: [
      GoRoute(
        path: '/host',
        builder: (context, state) => _Host(opened: opened),
      ),
    ],
  );
}

Future<void> _openForm(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<void> _fill(
  WidgetTester tester, {
  String name = 'Summer League',
  String season = '2027',
}) async {
  await tester.enterText(_field('League Name'), name);
  await tester.enterText(_field('Season Name'), season);
}

Future<void> _submit(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Create League'));
  await tester.pumpAndSettle();
}

void _setView(WidgetTester tester, double width, {double bottomInset = 0}) {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  tester.view.viewInsets = FakeViewPadding(bottom: bottomInset);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
}

void main() {
  setUpAll(loadBundledRoboto);

  group('layout by width', () {
    testWidgets('wide screen: a dialog', (tester) async {
      _setView(tester, 1000);
      await _pumpHost(tester, leagues: FakeLeagueService(), opened: _Opened());
      await _openForm(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('narrow screen: a bottom sheet', (tester) async {
      _setView(tester, 390);
      await _pumpHost(tester, leagues: FakeLeagueService(), opened: _Opened());
      await _openForm(tester);

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('no overflow at 320 dp with the keyboard open', (tester) async {
      _setView(tester, 320, bottomInset: 300);
      await _pumpHost(
        tester,
        leagues: FakeLeagueService(),
        opened: _Opened(),
        locale: const Locale('pl'),
      );
      await _openForm(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Nazwa ligi'), findsOneWidget);
    });
  });

  group('texts', () {
    testWidgets('English: title, fields, public hint and button', (
      tester,
    ) async {
      _setView(tester, 1000);
      await _pumpHost(tester, leagues: FakeLeagueService(), opened: _Opened());
      await _openForm(tester);

      expect(find.text('Create New League'), findsOneWidget);
      expect(find.text('League Name'), findsOneWidget);
      expect(find.text('Season Name'), findsOneWidget);
      expect(find.text('Start Date'), findsOneWidget);
      expect(find.text('Dec 7, 2026'), findsOneWidget);
      expect(find.text('Public League'), findsOneWidget);
      expect(
        find.text(
          'Public leagues can be viewed by anyone. Private leagues are only visible to you.',
        ),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(FilledButton, 'Create League'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
    });

    testWidgets('Polish: title, fields and button', (tester) async {
      _setView(tester, 1000);
      await _pumpHost(
        tester,
        leagues: FakeLeagueService(),
        opened: _Opened(),
        locale: const Locale('pl'),
      );
      await _openForm(tester);

      expect(find.text('Nowa liga'), findsOneWidget);
      expect(find.text('Nazwa ligi'), findsOneWidget);
      expect(find.text('Nazwa sezonu'), findsOneWidget);
      expect(find.text('Data startu'), findsOneWidget);
      expect(find.text('Liga publiczna'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Utwórz ligę'), findsOneWidget);
    });
  });

  group('validation', () {
    testWidgets('empty name and season show the required messages', (
      tester,
    ) async {
      _setView(tester, 1000);
      final fake = FakeLeagueService();
      await _pumpHost(tester, leagues: fake, opened: _Opened());
      await _openForm(tester);

      await _submit(tester);

      expect(find.text('League Name is required'), findsOneWidget);
      expect(find.text('Season Name is required'), findsOneWidget);
      expect(fake.recorder.countOf('create'), 0);
      expect(find.byType(Dialog), findsOneWidget);
    });

    testWidgets('101 characters show the length message in the field', (
      tester,
    ) async {
      _setView(tester, 1000);
      await _pumpHost(tester, leagues: FakeLeagueService(), opened: _Opened());
      await _openForm(tester);

      await _fill(tester, name: 'a' * 101);
      await _submit(tester);

      expect(
        find.text('League Name cannot exceed 100 characters'),
        findsOneWidget,
      );
    });

    testWidgets(
      'a tab in the name shows the control character message (S126)',
      (tester) async {
        _setView(tester, 1000);
        final fake = FakeLeagueService();
        await _pumpHost(tester, leagues: fake, opened: _Opened());
        await _openForm(tester);

        await _fill(tester, name: 'Summer\tLeague');
        await _submit(tester);

        expect(
          find.text('League Name cannot contain control characters'),
          findsOneWidget,
        );
        expect(fake.recorder.countOf('create'), 0);
      },
    );

    testWidgets('a pasted line break never reaches the validator (S126)', (
      tester,
    ) async {
      _setView(tester, 1000);
      final fake = FakeLeagueService();
      await _pumpHost(tester, leagues: fake, opened: _Opened());
      await _openForm(tester);

      // The single-line field drops line breaks before the app sees them, so the
      // request carries no control character and no error is shown.
      await _fill(tester, name: 'Summer\nLeague');
      await _submit(tester);

      expect(
        find.text('League Name cannot contain control characters'),
        findsNothing,
      );
      expect(fake.recorder.countOf('create'), 1);
      final input = fake.recorder.calls.single.args.single as CreateLeagueInput;
      expect(input.name.contains('\n'), isFalse);
    });

    testWidgets('Enter in the season field submits', (tester) async {
      _setView(tester, 1000);
      final fake = FakeLeagueService();
      final opened = _Opened();
      await _pumpHost(tester, leagues: fake, opened: opened);
      await _openForm(tester);

      await _fill(tester);
      await tester.tap(_field('Season Name'));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(fake.recorder.countOf('create'), 1);
      expect(opened.done, isTrue);
    });
  });

  group('date picker', () {
    testWidgets('past days are disabled: tapping one keeps today', (
      tester,
    ) async {
      _setView(tester, 1000);
      await _pumpHost(tester, leagues: FakeLeagueService(), opened: _Opened());
      await _openForm(tester);

      await tester.tap(find.text('Dec 7, 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('6'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('Dec 7, 2026'), findsOneWidget);
      expect(find.text('Dec 6, 2026'), findsNothing);
    });
  });

  group('submit', () {
    testWidgets('success closes the dialog and returns the league', (
      tester,
    ) async {
      _setView(tester, 1000);
      final fake = FakeLeagueService();
      final opened = _Opened();
      await _pumpHost(tester, leagues: fake, opened: opened);
      await _openForm(tester);

      await _fill(tester);
      await _submit(tester);

      expect(find.byType(Dialog), findsNothing);
      expect(opened.done, isTrue);
      expect(opened.league?.name, 'Summer League');
      final input = fake.recorder.calls.single.args.single as CreateLeagueInput;
      expect(input.startDate.toUtc(), DateTime(2026, 12, 7, 18).toUtc());
    });

    testWidgets('failure keeps the dialog open with the banner', (
      tester,
    ) async {
      _setView(tester, 1000);
      final fake = FakeLeagueService()..createError = const Network();
      final opened = _Opened();
      await _pumpHost(tester, leagues: fake, opened: opened);
      await _openForm(tester);

      await _fill(tester);
      await _submit(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(opened.done, isFalse);
      expect(
        find.text('Connection error. Check your internet connection.'),
        findsOneWidget,
      );
    });

    testWidgets('button is disabled with a spinner while saving', (
      tester,
    ) async {
      _setView(tester, 1000);
      final fake = _GatedLeagueService()..gate = Completer<Result<League>>();
      final opened = _Opened();
      await _pumpHost(tester, leagues: fake, opened: opened);
      await _openForm(tester);

      await _fill(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Create League'));
      await tester.pump();

      final button = tester.widget<FilledButton>(
        find.ancestor(
          of: find.byType(CircularProgressIndicator),
          matching: find.byType(FilledButton),
        ),
      );
      expect(button.onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
            .onPressed,
        isNull,
      );

      fake.gate!.complete(
        Ok(
          League(
            id: 'league-1',
            userId: 'user-1',
            name: 'Summer League',
            seasonName: '2027',
            status: LeagueStatus.planned,
            startDate: DateTime.utc(2026, 12, 7, 18),
            isPublic: false,
            createdAt: DateTime.utc(2026, 12, 7),
            updatedAt: DateTime.utc(2026, 12, 7),
            version: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(opened.done, isTrue);
    });
  });

  group('dismiss while saving', () {
    League saved() => League(
      id: 'league-1',
      userId: 'user-1',
      name: 'Summer League',
      seasonName: '2027',
      status: LeagueStatus.planned,
      startDate: DateTime.utc(2026, 12, 7, 18),
      isPublic: false,
      createdAt: DateTime.utc(2026, 12, 7),
      updatedAt: DateTime.utc(2026, 12, 7),
      version: 1,
    );

    /// Opens the form, fills it and starts a save that stays pending until the gate completes.
    Future<_GatedLeagueService> startSave(
      WidgetTester tester,
      _Opened opened,
    ) async {
      final fake = _GatedLeagueService()..gate = Completer<Result<League>>();
      await _pumpHost(tester, leagues: fake, opened: opened);
      await _openForm(tester);
      await _fill(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Create League'));
      await tester.pump();
      expect(fake.recorder.countOf('create'), 1);
      return fake;
    }

    testWidgets('dialog: a barrier tap mid-save keeps the form open', (
      tester,
    ) async {
      _setView(tester, 1000);
      final opened = _Opened();
      final fake = await startSave(tester, opened);

      await tester.tapAt(const Offset(5, 5));
      await tester.pump();

      expect(find.byType(Dialog), findsOneWidget);
      expect(opened.done, isFalse);

      fake.gate!.complete(Ok(saved()));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsNothing);
      expect(opened.league?.name, 'Summer League');
    });

    testWidgets('dialog: the back button mid-save keeps the form open', (
      tester,
    ) async {
      _setView(tester, 1000);
      final opened = _Opened();
      final fake = await startSave(tester, opened);

      await tester.binding.handlePopRoute();
      await tester.pump();

      expect(find.byType(Dialog), findsOneWidget);

      fake.gate!.complete(Ok(saved()));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsNothing);
      expect(opened.league?.name, 'Summer League');
    });

    testWidgets('sheet: a drag mid-save keeps the sheet open', (tester) async {
      _setView(tester, 390);
      final opened = _Opened();
      final fake = await startSave(tester, opened);

      await tester.drag(find.byType(BottomSheet), const Offset(0, 600));
      await tester.pump();

      expect(find.byType(BottomSheet), findsOneWidget);

      fake.gate!.complete(Ok(saved()));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(opened.league?.name, 'Summer League');
    });

    testWidgets('sheet: a barrier tap mid-save keeps the sheet open', (
      tester,
    ) async {
      _setView(tester, 390);
      final opened = _Opened();
      final fake = await startSave(tester, opened);

      await tester.tapAt(const Offset(5, 5));
      await tester.pump();
      expect(find.byType(BottomSheet), findsOneWidget);

      fake.gate!.complete(Ok(saved()));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(opened.league?.name, 'Summer League');
    });

    testWidgets('sheet: the back button mid-save keeps the sheet open', (
      tester,
    ) async {
      _setView(tester, 390);
      final opened = _Opened();
      final fake = await startSave(tester, opened);

      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(BottomSheet), findsOneWidget);

      fake.gate!.complete(Ok(saved()));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(opened.league?.name, 'Summer League');
    });
  });

  group('reset on close', () {
    testWidgets('reopening starts with empty fields', (tester) async {
      _setView(tester, 1000);
      await _pumpHost(tester, leagues: FakeLeagueService(), opened: _Opened());
      await _openForm(tester);
      await _fill(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();

      await _openForm(tester);

      final name = tester.widget<TextField>(
        find.descendant(
          of: _field('League Name'),
          matching: find.byType(TextField),
        ),
      );
      expect(name.controller!.text, isEmpty);
    });
  });
}
