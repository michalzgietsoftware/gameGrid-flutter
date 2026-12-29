import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/pages/admin/admin_user_details.dart';

import '../../fakes/fake_admin_service.dart';
import '../../helpers/bundled_fonts.dart';
import 'admin_test_support.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

FakeAdminService _service() => FakeAdminService(
  users: [
    adminTestUser(1, name: 'Ann Lee'),
    adminTestUser(2),
  ],
);

Future<void> _openDetails(WidgetTester tester) async {
  await tester.tap(find.text('user001@example.com'));
  await tester.pumpAndSettle();
}

Finder _inDetails(Finder finder) =>
    find.descendant(of: find.byType(AdminUserDetails), matching: finder);

Finder _dialogButton(String label) => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.widgetWithText(FilledButton, label),
);

/// The S144 Account block of the account details: name, e-mail, the three actions; each action asks first,
/// shows progress, refreshes the row on success and keeps its dialog open with the message on a refusal.
void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('the details show the Account block with the three actions', (
    tester,
  ) async {
    await pumpAdminPage(tester, service: _service());
    await _openDetails(tester);

    expect(_inDetails(find.text(_en.adminAccount)), findsOneWidget);
    expect(_inDetails(find.text(_en.adminFullName)), findsOneWidget);
    expect(_inDetails(find.text(_en.adminEditFullName)), findsOneWidget);
    expect(_inDetails(find.text(_en.adminChangeEmail)), findsOneWidget);
    expect(_inDetails(find.text(_en.adminSendReset)), findsOneWidget);
  });

  testWidgets('the Account block is in Polish', (tester) async {
    await pumpAdminPage(
      tester,
      service: _service(),
      locale: const Locale('pl'),
    );
    await _openDetails(tester);

    expect(_inDetails(find.text(_pl.adminAccount)), findsOneWidget);
    expect(_inDetails(find.text(_pl.adminSendReset)), findsOneWidget);
  });

  group('send password reset', () {
    testWidgets('asks first, then sends and says so', (tester) async {
      final service = _service();
      await pumpAdminPage(tester, service: service);
      await _openDetails(tester);

      await tester.tap(_inDetails(find.text(_en.adminSendReset)));
      await tester.pumpAndSettle();

      expect(
        find.text(_en.adminSendResetConfirm('user001@example.com')),
        findsOneWidget,
      );
      expect(service.recorder.countOf('sendPasswordReset'), 0);

      await tester.tap(_dialogButton(_en.adminSendReset));
      await tester.pumpAndSettle();

      expect(service.recorder.calls.last.method, 'sendPasswordReset');
      expect(service.recorder.calls.last.args, ['u1']);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(_en.adminResetSent), findsOneWidget);
    });

    testWidgets('Cancel sends nothing', (tester) async {
      final service = _service();
      await pumpAdminPage(tester, service: service);
      await _openDetails(tester);

      await tester.tap(_inDetails(find.text(_en.adminSendReset)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_en.commonCancel));
      await tester.pumpAndSettle();

      expect(service.recorder.countOf('sendPasswordReset'), 0);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('shows progress while sending and disables the button', (
      tester,
    ) async {
      final service = _service()..accountGate = Completer<void>();
      await pumpAdminPage(tester, service: service);
      await _openDetails(tester);
      await tester.tap(_inDetails(find.text(_en.adminSendReset)));
      await tester.pumpAndSettle();

      await tester.tap(_dialogButton(_en.adminSendReset));
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.ancestor(
                of: _inDetails(find.text(_en.adminSendReset)),
                matching: find.byType(OutlinedButton),
              ),
            )
            .onPressed,
        isNull,
      );

      service.accountGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('a refusal keeps the dialog open with the message', (
      tester,
    ) async {
      final service = _service()..accountError = const Forbidden();
      await pumpAdminPage(tester, service: service);
      await _openDetails(tester);
      await tester.tap(_inDetails(find.text(_en.adminSendReset)));
      await tester.pumpAndSettle();

      await tester.tap(_dialogButton(_en.adminSendReset));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(_en.errorForbidden), findsOneWidget);
      expect(find.text(_en.adminResetSent), findsNothing);
    });
  });

  group('change name', () {
    testWidgets('validates, saves, refreshes the row and says so', (
      tester,
    ) async {
      final service = _service();
      await pumpAdminPage(tester, service: service);
      await _openDetails(tester);
      await tester.tap(_inDetails(find.text(_en.adminEditFullName)));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, 'Ann Lee'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '   ');
      await tester.tap(find.text(_en.commonSave));
      await tester.pumpAndSettle();
      expect(find.text(_en.commonRequired(_en.adminFullName)), findsOneWidget);
      expect(service.recorder.countOf('updateFullName'), 0);

      await tester.enterText(find.byType(TextField).last, 'x' * 101);
      await tester.tap(find.text(_en.commonSave));
      await tester.pumpAndSettle();
      expect(
        find.text(_en.validationMaxLength100(_en.adminFullName)),
        findsOneWidget,
      );
      expect(service.recorder.countOf('updateFullName'), 0);

      await tester.enterText(find.byType(TextField).last, ' Annie Lee ');
      await tester.tap(find.text(_en.commonSave));
      await tester.pumpAndSettle();

      expect(service.recorder.calls.last.args, ['u1', 'Annie Lee']);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(_en.adminFullNameChanged), findsOneWidget);
      // the details and the list row show the new name
      expect(_inDetails(find.text('Annie Lee')), findsWidgets);
      expect(find.text('Ann Lee'), findsNothing);
    });

    testWidgets('cannot be dismissed while the call runs', (tester) async {
      final service = _service()..accountGate = Completer<void>();
      await pumpAdminPage(tester, service: service);
      await _openDetails(tester);
      await tester.tap(_inDetails(find.text(_en.adminEditFullName)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_en.commonSave));
      await tester.pump();
      expect(service.recorder.countOf('updateFullName'), 1);

      // a tap outside the dialog and the back gesture both go through maybePop
      // (the progress indicator animates, so pump instead of settling)
      await tester.tapAt(const Offset(2, 2));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(AlertDialog), findsOneWidget);

      service.accountGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('a server refusal keeps the dialog open', (tester) async {
      final service = _service()
        ..accountError = const Validation({'fullName': 'tooLong'}, null);
      await pumpAdminPage(tester, service: service);
      await _openDetails(tester);
      await tester.tap(_inDetails(find.text(_en.adminEditFullName)));
      await tester.pumpAndSettle();

      await tester.tap(find.text(_en.commonSave));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.text(_en.validationMaxLength100(_en.adminFullName)),
        findsOneWidget,
      );
    });
  });

  group('change e-mail', () {
    testWidgets('shows the note, validates, saves and refreshes the row', (
      tester,
    ) async {
      final service = _service();
      await pumpAdminPage(tester, service: service);
      await _openDetails(tester);
      await tester.tap(_inDetails(find.text(_en.adminChangeEmail)));
      await tester.pumpAndSettle();

      expect(find.text(_en.adminChangeEmailNote), findsOneWidget);
      await tester.tap(find.text(_en.commonSave));
      await tester.pumpAndSettle();
      expect(find.text(_en.commonRequired(_en.adminNewEmail)), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'not-an-email');
      await tester.tap(find.text(_en.commonSave));
      await tester.pumpAndSettle();
      expect(find.text(_en.validationEmailInvalid), findsOneWidget);
      expect(service.recorder.countOf('changeEmail'), 0);

      await tester.enterText(find.byType(TextField).last, ' New@Example.com ');
      await tester.tap(find.text(_en.commonSave));
      await tester.pumpAndSettle();

      expect(service.recorder.calls.last.args, ['u1', 'new@example.com']);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text(_en.adminEmailChanged), findsOneWidget);
      expect(find.text('new@example.com'), findsWidgets);
      expect(find.text('user001@example.com'), findsNothing);
    });

    testWidgets('an address in use keeps the dialog open with the message', (
      tester,
    ) async {
      final service = _service()
        ..accountError = const Conflict(ConflictKind.emailTaken);
      await pumpAdminPage(tester, service: service);
      await _openDetails(tester);
      await tester.tap(_inDetails(find.text(_en.adminChangeEmail)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, 'taken@example.com');
      await tester.tap(find.text(_en.commonSave));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(_en.adminEmailTaken), findsOneWidget);
      expect(find.text('user001@example.com'), findsWidgets);
    });

    testWidgets('the current address is refused with its message', (
      tester,
    ) async {
      final service = _service()
        ..accountError = const Conflict(ConflictKind.sameEmail);
      await pumpAdminPage(tester, service: service);
      await _openDetails(tester);
      await tester.tap(_inDetails(find.text(_en.adminChangeEmail)));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).last,
        'user001@example.com',
      );
      await tester.tap(find.text(_en.commonSave));
      await tester.pumpAndSettle();

      expect(find.text(_en.adminSameEmail), findsOneWidget);
    });
  });
}
