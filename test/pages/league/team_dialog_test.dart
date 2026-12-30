import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/pages/auth/auth_error_banner.dart';

import '../../fakes/fake_team_link_service.dart';
import '../../fakes/fake_team_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/team_dialog_helpers.dart';

/// Whether the text field [label] holds the keyboard focus.
bool _hasFocus(WidgetTester tester, String label) => tester
    .widget<EditableText>(
      find.descendant(of: field(label), matching: find.byType(EditableText)),
    )
    .focusNode
    .hasFocus;

/// Search debounce of the controller (S98): pump past it after each keystroke.
const Duration _debounce = Duration(milliseconds: 310);

void main() {
  setUpAll(loadBundledRoboto);

  group('focus and Enter (S164)', () {
    testWidgets('add: the name field has focus when the dialog opens', (
      tester,
    ) async {
      setView(tester, 1000);
      await pumpHost(tester, fake: FakeTeamService());
      await openDialog(tester);

      expect(_hasFocus(tester, 'Team Name'), isTrue);
    });

    testWidgets('edit: the name field has focus when the dialog opens', (
      tester,
    ) async {
      setView(tester, 1000);
      final lions = team('t1', 'Lions');
      await pumpHost(
        tester,
        fake: FakeTeamService(teams: [lions]),
        editing: lions,
      );
      await openDialog(tester);

      expect(_hasFocus(tester, 'Team Name'), isTrue);
    });

    testWidgets('Enter with the suggestion list open saves the typed name', (
      tester,
    ) async {
      setView(tester, 1000);
      final fake = FakeTeamService();
      await pumpHost(
        tester,
        fake: fake,
        links: FakeTeamLinkService(suggestions: const [], teams: fake),
      );
      await openDialog(tester);

      await enter(tester, name: 'Lions');
      await tester.pump(_debounce);
      expect(find.text('Add "Lions" as a new team'), findsOneWidget);

      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();

      expect(fake.recorder.countOf('add'), 1);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Team added successfully!'), findsOneWidget);
      expect(find.text('Lions'), findsOneWidget);
    });

    testWidgets('Enter with the list closed moves to the logo field', (
      tester,
    ) async {
      setView(tester, 1000);
      final fake = FakeTeamService();
      await pumpHost(tester, fake: fake);
      await openDialog(tester);

      await enter(tester, name: 'Lions');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();

      expect(_hasFocus(tester, 'Logo (URL)'), isTrue);
      expect(fake.recorder.countOf('add'), 0);
      expect(find.byType(Dialog), findsOneWidget);
    });

    testWidgets('Enter in the logo field saves', (tester) async {
      setView(tester, 1000);
      final fake = FakeTeamService();
      await pumpHost(tester, fake: fake);
      await openDialog(tester);

      await enter(tester, name: 'Lions');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(fake.recorder.countOf('add'), 1);
      expect(find.byType(Dialog), findsNothing);
    });
  });

  group('layout by width', () {
    testWidgets('wide screen: a dialog', (tester) async {
      setView(tester, 1000);
      await pumpHost(tester, fake: FakeTeamService());
      await openDialog(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('narrow screen: a bottom sheet', (tester) async {
      setView(tester, 390);
      await pumpHost(tester, fake: FakeTeamService());
      await openDialog(tester);

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
    });
  });

  group('texts', () {
    testWidgets('add form: title, fields and Save in English', (tester) async {
      setView(tester, 1000);
      await pumpHost(tester, fake: FakeTeamService());
      await openDialog(tester);

      expect(find.text('Add new team'), findsOneWidget);
      expect(field('Team Name'), findsOneWidget);
      expect(field('Logo (URL)'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
    });

    testWidgets('add form in Polish', (tester) async {
      setView(tester, 1000);
      await pumpHost(
        tester,
        fake: FakeTeamService(),
        locale: const Locale('pl'),
      );
      await openDialog(tester);

      expect(find.text('Nowa drużyna'), findsOneWidget);
      expect(field('Nazwa drużyny'), findsOneWidget);
      expect(field('Logo (URL)'), findsOneWidget);
    });

    testWidgets('edit form: title, prefilled fields in English', (
      tester,
    ) async {
      setView(tester, 1000);
      final lions = team('t1', 'Lions', logo: 'https://a.io/lions.png');
      await pumpHost(
        tester,
        fake: FakeTeamService(teams: [lions]),
        editing: lions,
      );
      await openDialog(tester);

      expect(find.text('Edit team'), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: field('Team Name'),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        'Lions',
      );
      expect(find.text('https://a.io/lions.png'), findsOneWidget);
    });

    testWidgets('edit form in Polish', (tester) async {
      setView(tester, 1000);
      final lions = team('t1', 'Lions');
      await pumpHost(
        tester,
        fake: FakeTeamService(teams: [lions]),
        editing: lions,
        locale: const Locale('pl'),
      );
      await openDialog(tester);

      expect(find.text('Edytuj drużynę'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Zapisz'), findsOneWidget);
    });
  });

  group('validation', () {
    testWidgets('empty name shows the required message, no call', (
      tester,
    ) async {
      setView(tester, 1000);
      final fake = FakeTeamService();
      await pumpHost(tester, fake: fake);
      await openDialog(tester);

      await tapSave(tester);

      expect(find.text('Team name is required'), findsOneWidget);
      expect(fake.recorder.countOf('add'), 0);
    });

    testWidgets('101 characters show the length message', (tester) async {
      setView(tester, 1000);
      await pumpHost(tester, fake: FakeTeamService());
      await openDialog(tester);

      await enter(tester, name: 'a' * 101);
      await tapSave(tester);

      expect(
        find.text('Team name cannot exceed 100 characters'),
        findsOneWidget,
      );
    });

    testWidgets(
      'a logo that is not an absolute http URL shows the URL message',
      (tester) async {
        setView(tester, 1000);
        final fake = FakeTeamService();
        await pumpHost(tester, fake: fake);
        await openDialog(tester);

        await enter(tester, name: 'Lions', logo: 'example.com/logo.png');
        await tapSave(tester);

        expect(find.text('Logo must be a valid URL'), findsOneWidget);
        expect(fake.recorder.countOf('add'), 0);
      },
    );

    testWidgets('Polish validation messages', (tester) async {
      setView(tester, 1000);
      await pumpHost(
        tester,
        fake: FakeTeamService(),
        locale: const Locale('pl'),
      );
      await openDialog(tester);

      await tester.enterText(field('Nazwa drużyny'), '  ');
      await tester.enterText(field('Logo (URL)'), 'nope');
      await tapSave(tester, label: 'Zapisz');

      expect(find.text('Nazwa drużyny jest wymagana'), findsOneWidget);
      expect(find.text('Logo musi być poprawnym adresem URL'), findsOneWidget);
    });
  });

  group('submit', () {
    testWidgets('add: success closes, snackbar, and the list shows the team', (
      tester,
    ) async {
      setView(tester, 1000);
      final fake = FakeTeamService();
      await pumpHost(tester, fake: fake);
      await openDialog(tester);

      await enter(tester, name: '  Lions  ');
      await tapSave(tester);

      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Team added successfully!'), findsOneWidget);
      expect(find.text('Lions'), findsOneWidget);
      expect(fake.recorder.countOf('list'), greaterThanOrEqualTo(2));
    });

    testWidgets('duplicate name is a field error and the dialog stays open', (
      tester,
    ) async {
      setView(tester, 1000);
      await pumpHost(
        tester,
        fake: FakeTeamService(teams: [team('t1', 'Lions')]),
      );
      await openDialog(tester);

      await enter(tester, name: 'Lions');
      await tapSave(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Team already exists'), findsOneWidget);
      expect(find.byType(AuthErrorBanner), findsNothing);
      expect(find.text('Team added successfully!'), findsNothing);
    });

    testWidgets('a network failure shows the banner, not a field error', (
      tester,
    ) async {
      setView(tester, 1000);
      await pumpHost(
        tester,
        fake: FakeTeamService()..addError = const Network(),
      );
      await openDialog(tester);

      await enter(tester, name: 'Lions');
      await tapSave(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(AuthErrorBanner), findsOneWidget);
      expect(
        find.text('Connection error. Check your internet connection.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'edit: changed name saves, snackbar, the list shows the new name',
      (tester) async {
        setView(tester, 1000);
        final lions = team('t1', 'Lions');
        final fake = FakeTeamService(teams: [lions]);
        await pumpHost(tester, fake: fake, editing: lions);
        await openDialog(tester);

        await enter(tester, name: 'Tigers');
        await tapSave(tester);

        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Team updated successfully!'), findsOneWidget);
        expect(find.text('Tigers'), findsOneWidget);
        expect(find.text('Lions'), findsNothing);
      },
    );

    testWidgets(
      'edit with nothing changed closes without a snackbar or update',
      (tester) async {
        setView(tester, 1000);
        final lions = team('t1', 'Lions');
        final fake = FakeTeamService(teams: [lions]);
        await pumpHost(tester, fake: fake, editing: lions);
        await openDialog(tester);

        await tapSave(tester);

        expect(find.byType(Dialog), findsNothing);
        expect(find.text('Team updated successfully!'), findsNothing);
        expect(fake.recorder.countOf('update'), 0);
      },
    );

    testWidgets('edit renaming to another team name is a field error', (
      tester,
    ) async {
      setView(tester, 1000);
      final lions = team('t1', 'Lions');
      await pumpHost(
        tester,
        fake: FakeTeamService(teams: [lions, team('t2', 'Tigers')]),
        editing: lions,
      );
      await openDialog(tester);

      await enter(tester, name: 'Tigers');
      await tapSave(tester);

      expect(find.text('Team already exists'), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget);
    });
  });
}
