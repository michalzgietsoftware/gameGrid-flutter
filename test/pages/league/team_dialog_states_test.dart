import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/team.dart';

import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/team_dialog_helpers.dart';

/// Holds the add until [gate] completes, so a save stays in flight.
class _GatedTeamService extends FakeTeamService {
  Completer<void>? gate;

  @override
  Future<Result<Team>> add(
    String leagueId, {
    required String name,
    String? logoUrl,
  }) async {
    await gate?.future;
    return super.add(leagueId, name: name, logoUrl: logoUrl);
  }
}

void main() {
  setUpAll(loadBundledRoboto);

  group('saving', () {
    testWidgets('fields, Save and Cancel are disabled with a spinner', (
      tester,
    ) async {
      setView(tester, 1000);
      final fake = _GatedTeamService()..gate = Completer<void>();
      await pumpHost(tester, fake: fake);
      await openDialog(tester);
      await enter(tester, name: 'Lions');

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();

      final button = tester.widget<FilledButton>(
        find.ancestor(
          of: find.byType(CircularProgressIndicator),
          matching: find.byType(FilledButton),
        ),
      );
      expect(button.onPressed, isNull);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
            .onPressed,
        isNull,
      );
      expect(tester.widget<TextFormField>(field('Team Name')).enabled, isFalse);

      fake.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('dialog: the back button mid-save keeps the form open', (
      tester,
    ) async {
      setView(tester, 1000);
      final fake = _GatedTeamService()..gate = Completer<void>();
      await pumpHost(tester, fake: fake);
      await openDialog(tester);
      await enter(tester, name: 'Lions');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pump();

      expect(find.byType(Dialog), findsOneWidget);

      fake.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Team added successfully!'), findsOneWidget);
    });

    testWidgets('dialog: a barrier tap mid-save keeps the form open', (
      tester,
    ) async {
      setView(tester, 1000);
      final fake = _GatedTeamService()..gate = Completer<void>();
      await pumpHost(tester, fake: fake);
      await openDialog(tester);
      await enter(tester, name: 'Lions');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();

      await tester.tapAt(const Offset(4, 4));
      await tester.pump();

      expect(find.byType(Dialog), findsOneWidget);

      fake.gate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('sheet: the back button mid-save keeps the sheet open', (
      tester,
    ) async {
      setView(tester, 390);
      final fake = _GatedTeamService()..gate = Completer<void>();
      await pumpHost(tester, fake: fake);
      await openDialog(tester);
      await enter(tester, name: 'Lions');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pump();

      expect(find.byType(BottomSheet), findsOneWidget);

      fake.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
    });
  });

  group('small screens', () {
    testWidgets(
      '320 dp in English: sheet with the keyboard open, no overflow',
      (tester) async {
        setView(tester, 320, bottomInset: 300);
        await pumpHost(tester, fake: FakeTeamService());
        await openDialog(tester);

        expect(tester.takeException(), isNull);
        expect(field('Team Name'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
      },
    );

    testWidgets('320 dp in Polish with a long name error: no overflow', (
      tester,
    ) async {
      setView(tester, 320, bottomInset: 300);
      await pumpHost(
        tester,
        fake: FakeTeamService(),
        locale: const Locale('pl'),
      );
      await openDialog(tester);

      await tester.enterText(field('Nazwa drużyny'), 'a' * 101);
      await tester.tap(find.widgetWithText(FilledButton, 'Zapisz'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text('Nazwa drużyny nie może przekraczać 100 znaków'),
        findsOneWidget,
      );
    });

    testWidgets(
      '320 dp in Polish with the edit form and a long duplicate error',
      (tester) async {
        setView(tester, 320);
        final lions = team('t1', 'Lions', logo: 'https://a.io/lions.png');
        await pumpHost(
          tester,
          fake: FakeTeamService(teams: [lions, team('t2', 'Tigers')]),
          editing: lions,
          locale: const Locale('pl'),
        );
        await openDialog(tester);

        await tester.enterText(field('Nazwa drużyny'), 'Tigers');
        await tester.tap(find.widgetWithText(FilledButton, 'Zapisz'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Drużyna już istnieje'), findsOneWidget);
      },
    );
  });
}
