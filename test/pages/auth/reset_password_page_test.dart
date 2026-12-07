import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/pages/auth/reset_password_page.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_supabase_helpers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

void main() {
  late FakeAuthService auth;

  tearDown(() async {
    await auth.close();
  });

  /// Pumps the page with the auth fake of the test dependencies.
  Future<void> pump(WidgetTester tester, {Locale? locale}) {
    final deps = testAppDependencies();
    auth = deps.auth as FakeAuthService;
    return pumpApp(
      tester,
      const ResetPasswordPage(),
      deps: deps,
      locale: locale ?? const Locale('en'),
    );
  }

  Finder submitButton(String label) => find.widgetWithText(FilledButton, label);

  testWidgets('renders the labels in English', (tester) async {
    await pump(tester);

    expect(find.text('Reset password'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(submitButton('Send reset link'), findsOneWidget);
    expect(find.text('Back to sign in'), findsOneWidget);
  });

  testWidgets('renders the labels in Polish', (tester) async {
    await pump(tester, locale: const Locale('pl'));

    expect(find.text('Resetowanie hasła'), findsOneWidget);
    expect(find.text('E-mail'), findsOneWidget);
    expect(submitButton('Wyślij link'), findsOneWidget);
    expect(find.text('Wróć do logowania'), findsOneWidget);
  });

  testWidgets('the email field exposes the email autofill hint', (
    tester,
  ) async {
    await pump(tester);

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.autofillHints, [AutofillHints.email]);
  });

  testWidgets('invalid email shows the format message and no call is made', (
    tester,
  ) async {
    await pump(tester);

    await tester.enterText(find.byType(TextFormField), 'not-an-email');
    await tester.tap(submitButton('Send reset link'));
    await tester.pump();

    expect(find.text('Invalid email format'), findsOneWidget);
    expect(auth.recorder.countOf('requestPasswordReset'), 0);
  });

  testWidgets('empty email shows the required message', (tester) async {
    await pump(tester);

    await tester.tap(submitButton('Send reset link'));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(auth.recorder.countOf('requestPasswordReset'), 0);
  });

  testWidgets('success replaces the form with the message and a back button', (
    tester,
  ) async {
    await pump(tester);

    await tester.enterText(find.byType(TextFormField), 'player@example.com');
    await tester.tap(submitButton('Send reset link'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        "If an account with that email exists, we've sent a password reset "
        'link. The link will be active for 1 hour.',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextFormField), findsNothing);
    expect(submitButton('Send reset link'), findsNothing);
    expect(submitButton('Back to sign in'), findsOneWidget);
    expect(auth.recorder.calls.single.args, ['player@example.com']);
  });

  testWidgets('a network failure shows the banner and re-enables the button', (
    tester,
  ) async {
    await pump(tester);
    auth.requestPasswordResetResult = err(const Network());

    await tester.enterText(find.byType(TextFormField), 'player@example.com');
    await tester.tap(submitButton('Send reset link'));
    await tester.pumpAndSettle();

    expect(
      find.text('Connection error. Check your internet connection.'),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      tester.widget<FilledButton>(submitButton('Send reset link')).onPressed,
      isNotNull,
    );
  });

  testWidgets('Enter in the email field submits', (tester) async {
    await pump(tester);

    await tester.enterText(find.byType(TextFormField), 'player@example.com');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(auth.recorder.countOf('requestPasswordReset'), 1);
    expect(find.text('Back to sign in'), findsOneWidget);
  });
}
