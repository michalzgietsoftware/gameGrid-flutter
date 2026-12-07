import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/schedule_controller.dart';
import 'package:game_grid/controllers/teams_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/league_rules.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/league.dart';
import 'package:game_grid/models/team.dart';
import 'package:game_grid/pages/league/delete_team_dialog.dart';
import 'package:game_grid/pages/league/teams_tab.dart';

import '../../fakes/fake_schedule_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

League _league() {
  final created = DateTime.utc(2026, 1, 1, 12);
  return League(
    id: 'l1',
    userId: 'user-1',
    name: 'Summer Cup',
    seasonName: 'Season 2027',
    status: LeagueStatus.planned,
    startDate: DateTime.utc(2027, 3, 1, 12),
    isPublic: false,
    createdAt: created,
    updatedAt: created,
    version: 1,
  );
}

Team _team(String id, String name) => Team(id: id, leagueId: 'l1', name: name);

/// Holds the anonymising delete until [gate] completes (an in-flight request).
class _GatedFake extends FakeTeamService {
  _GatedFake({super.teams});

  Completer<void>? gate;

  /// Calls that reached the service (counted on entry, before the gate).
  int starts = 0;

  @override
  Future<Result<void>> anonymizeDelete(Team team) async {
    starts++;
    final pending = gate;
    if (pending != null) await pending.future;
    return super.anonymizeDelete(team);
  }
}

/// The Teams tab with its real Delete wiring: the page's `onDelete` opens [showDeleteTeamDialog].
Future<TeamsController> _pump(
  WidgetTester tester, {
  required FakeTeamService fake,
  Locale locale = const Locale('en'),
}) async {
  final controller = TeamsController(fake, 'l1');
  await controller.load();
  addTearDown(controller.dispose);
  await pumpApp(
    tester,
    Scaffold(
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => TeamsTab(
          controller: controller,
          league: _league(),
          rules: LeagueRules(const FeatureFlags.allOn()),
          schedule: ScheduleController(FakeScheduleService()),
          onScheduleCreated: () {},
          onAdd: () {},
          onEdit: (_) {},
          onDelete: (team) =>
              showDeleteTeamDialog(context, teams: controller, team: team),
        ),
      ),
    ),
    deps: testAppDependencies(),
    locale: locale,
  );
  await tester.pumpAndSettle();
  return controller;
}

/// Taps the card's Delete button (a TextButton) for the first team.
Future<void> _openDialog(WidgetTester tester, {String label = 'Delete'}) async {
  await tester.tap(find.widgetWithText(TextButton, label).first);
  await tester.pumpAndSettle();
}

/// The Delete (confirm) button inside the open dialog.
Finder _confirmButton(String label) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(FilledButton, label),
);

/// The only button of type [T] in the dialog (used while pending, when the label is a spinner).
Finder _dialogButtonOfType<T extends ButtonStyleButton>() =>
    find.descendant(of: find.byType(AlertDialog), matching: find.byType(T));

Finder _cancelButton(String label) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(TextButton, label),
);

void setView(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUpAll(loadBundledRoboto);

  group('confirm dialog', () {
    testWidgets(
      'shows the team name, the anonymising note and the cannot-undo line',
      (tester) async {
        await _pump(
          tester,
          fake: FakeTeamService(teams: [_team('t1', 'Bears')]),
        );
        await _openDialog(tester);

        expect(find.text(_en.teamDeleteTitle), findsOneWidget);
        expect(
          find.textContaining('Are you sure you want to delete team "Bears"?'),
          findsOneWidget,
        );
        expect(find.textContaining(_en.teamDeleteNote), findsOneWidget);
        expect(find.text(_en.commonCannotUndo), findsOneWidget);
      },
    );

    testWidgets('Cancel closes the dialog and changes nothing', (tester) async {
      final fake = FakeTeamService(teams: [_team('t1', 'Bears')]);
      await _pump(tester, fake: fake);
      await _openDialog(tester);

      await tester.tap(_cancelButton(_en.commonCancel));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(fake.recorder.countOf('anonymizeDelete'), 0);
      expect(find.text('Bears'), findsOneWidget);
      expect(find.text(_en.teamDeleted), findsNothing);
    });

    testWidgets(
      'Delete anonymises the team: snackbar, the card shows the [Deleted Team] name',
      (tester) async {
        final fake = FakeTeamService(teams: [_team('t1', 'Bears')]);
        await _pump(tester, fake: fake);
        await _openDialog(tester);

        await tester.tap(_confirmButton(_en.commonDelete));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(fake.recorder.countOf('anonymizeDelete'), 1);
        expect(find.text(_en.teamDeleted), findsOneWidget);
        expect(find.text('[Deleted Team] Bears'), findsOneWidget);
        expect(find.text('Bears'), findsNothing);
      },
    );

    testWidgets(
      'a frozen league (Conflict) shows the friendly message and keeps the dialog open',
      (tester) async {
        final fake = FakeTeamService(teams: [_team('t1', 'Bears')])
          ..anonymizeDeleteError = const Conflict(
            ConflictKind.leagueStateForbidsTeamChange,
          );
        await _pump(tester, fake: fake);
        await _openDialog(tester);

        await tester.tap(_confirmButton(_en.commonDelete));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text(_en.conflictTeamsFrozen), findsOneWidget);
        expect(find.text(_en.teamDeleted), findsNothing);
        expect(find.text('Bears'), findsOneWidget);
      },
    );

    testWidgets(
      'while the request is in flight the buttons are disabled and the dialog cannot be dismissed',
      (tester) async {
        final fake = _GatedFake(teams: [_team('t1', 'Bears')])
          ..gate = Completer<void>();
        await _pump(tester, fake: fake);
        await _openDialog(tester);

        await tester.tap(_confirmButton(_en.commonDelete));
        await tester.pump();

        expect(
          tester
              .widget<FilledButton>(_dialogButtonOfType<FilledButton>())
              .onPressed,
          isNull,
          reason: 'a second tap cannot start another request',
        );
        expect(
          tester
              .widget<TextButton>(_dialogButtonOfType<TextButton>())
              .onPressed,
          isNull,
        );

        // Barrier tap and the back button are both blocked while pending.
        await tester.tapAt(const Offset(5, 5));
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(fake.starts, 1);

        fake.gate!.complete();
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('[Deleted Team] Bears'), findsOneWidget);
        expect(fake.starts, 1);
      },
    );
  });

  group('small screens', () {
    testWidgets('320 dp in English: dialog with the long name, no overflow', (
      tester,
    ) async {
      setView(tester, 320);
      await _pump(
        tester,
        fake: FakeTeamService(
          teams: [_team('t1', 'A very long team name that wraps')],
        ),
      );
      await _openDialog(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining(_en.teamDeleteNote), findsOneWidget);
    });

    testWidgets(
      '320 dp in Polish: dialog with the frozen message, no overflow',
      (tester) async {
        setView(tester, 320);
        await _pump(
          tester,
          fake: FakeTeamService(teams: [_team('t1', 'Bears')])
            ..anonymizeDeleteError = const Conflict(
              ConflictKind.leagueStateForbidsTeamChange,
            ),
          locale: const Locale('pl'),
        );
        await _openDialog(tester, label: _pl.commonDelete);

        await tester.tap(_confirmButton(_pl.commonDelete));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text(_pl.teamDeleteTitle), findsOneWidget);
        expect(find.text(_pl.conflictTeamsFrozen), findsOneWidget);
      },
    );
  });
}
