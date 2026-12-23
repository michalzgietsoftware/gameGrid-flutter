import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/pages/auth/register_page.dart';

import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_supabase_helpers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

void main() {
  late FakeAuthService auth;

  setUp(() {
    auth = FakeAuthService();
  });

  tearDown(() async {
    await auth.close();
  });

  /// Pumps the page with a fresh fake auth service (test dependencies use their own).
  Future<void> pump(
    WidgetTester tester, {
    Locale? locale,
    ClientOrigin? client,
  }) {
    final deps = testAppDependencies();
    auth = deps.auth as FakeAuthService;
    return pumpApp(
      tester,
      RegisterPage(client: client),
      deps: deps,
      locale: locale ?? const Locale('en'),
    );
  }

  Future<void> fill(
    WidgetTester tester, {
    String email = 'player@example.com',
    String password = 'secret123',
    String confirm = 'secret123',
  }) async {
    await tester.enterText(find.byType(TextFormField).at(0), email);
    await tester.enterText(find.byType(TextFormField).at(1), password);
    await tester.enterText(find.byType(TextFormField).at(2), confirm);
  }

  Finder submitButton(String label) => find.widgetWithText(FilledButton, label);

  testWidgets('renders the labels in English', (tester) async {
    await pump(tester);

    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);
    expect(submitButton('Sign up'), findsOneWidget);
    expect(find.text('Go to sign in'), findsOneWidget);
  });

  testWidgets('renders the labels in Polish', (tester) async {
    await pump(tester, locale: const Locale('pl'));

    expect(find.text('Utwórz konto'), findsOneWidget);
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Hasło'), findsOneWidget);
    expect(find.text('Powtórz hasło'), findsOneWidget);
    expect(submitButton('Zarejestruj'), findsOneWidget);
    expect(find.text('Przejdź do logowania'), findsOneWidget);
  });

  testWidgets('fields expose the new-password autofill hints', (tester) async {
    await pump(tester);

    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields[0].autofillHints, [AutofillHints.email]);
    expect(fields[1].autofillHints, [AutofillHints.newPassword]);
    expect(fields[2].autofillHints, [AutofillHints.newPassword]);
    expect(fields[1].obscureText, isTrue);
    expect(fields[2].obscureText, isTrue);
  });

  testWidgets('empty fields show the required messages and no call is made', (
    tester,
  ) async {
    await pump(tester);

    await tester.tap(submitButton('Sign up'));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(find.text('Confirm password is required'), findsOneWidget);
    expect(auth.recorder.countOf('signUp'), 0);
  });

  testWidgets('a short password shows the minimum length message', (
    tester,
  ) async {
    await pump(tester);

    await fill(tester, password: 'short', confirm: 'short');
    await tester.tap(submitButton('Sign up'));
    await tester.pump();

    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
    expect(auth.recorder.countOf('signUp'), 0);
  });

  testWidgets('a mismatched confirmation shows the mismatch message', (
    tester,
  ) async {
    await pump(tester);

    await fill(tester, confirm: 'secret124');
    await tester.tap(submitButton('Sign up'));
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(auth.recorder.countOf('signUp'), 0);
  });

  testWidgets('success replaces the form with the check-inbox state', (
    tester,
  ) async {
    await pump(tester);

    await fill(tester);
    await tester.tap(submitButton('Sign up'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'We sent a verification email to player@example.com. '
        'Click the link to activate your account.',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextFormField), findsNothing);
    expect(submitButton('Sign up'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Go to sign in'), findsOneWidget);
  });

  testWidgets('a duplicate email shows the already-exists banner', (
    tester,
  ) async {
    await pump(tester);
    auth.signUpResult = err(
      const Conflict(ConflictKind.emailAlreadyRegistered),
    );

    await fill(tester);
    await tester.tap(submitButton('Sign up'));
    await tester.pumpAndSettle();

    expect(
      find.text('A user with this email address already exists'),
      findsOneWidget,
    );
    expect(find.byType(TextFormField), findsNWidgets(3));
  });

  testWidgets('a network failure shows the banner and re-enables the button', (
    tester,
  ) async {
    await pump(tester);
    auth.signUpResult = err(const Network());

    await fill(tester);
    await tester.tap(submitButton('Sign up'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<FilledButton>(find.byType(FilledButton).first).onPressed,
      isNotNull,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text('Connection error. Check your internet connection.'),
      findsOneWidget,
    );
  });

  testWidgets('shows the policy notice and the privacy policy link (S101)', (
    tester,
  ) async {
    await pump(tester);

    expect(
      find.text('By creating an account you accept the privacy policy.'),
      findsOneWidget,
    );
    // One in the version footer, one under the form.
    expect(find.widgetWithText(TextButton, 'Privacy policy'), findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byType(Form),
        matching: find.widgetWithText(TextButton, 'Privacy policy'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the policy notice and link are Polish in Polish', (
    tester,
  ) async {
    await pump(tester, locale: const Locale('pl'));

    expect(
      find.text('Zakładając konto, akceptujesz politykę prywatności.'),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(Form),
        matching: find.widgetWithText(TextButton, 'Polityka prywatności'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Enter in the confirmation field submits', (tester) async {
    await pump(tester);

    await fill(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(auth.recorder.countOf('signUp'), 1);
    expect(auth.recorder.calls.single.args, [
      'player@example.com',
      'secret123',
    ]);
  });

  testWidgets('no client: the sign-up passes no client (plain flow)', (
    tester,
  ) async {
    await pump(tester);

    await fill(tester);
    await tester.tap(submitButton('Sign up'));
    await tester.pump();
    await tester.pump();

    expect(auth.recorder.countOf('signUp'), 1);
    expect(auth.lastSignUpClient, isNull);
  });

  testWidgets('client=volleyref: the sign-up passes the client', (
    tester,
  ) async {
    await pump(tester, client: ClientOrigin.volleyref);

    await fill(tester);
    await tester.tap(submitButton('Sign up'));
    await tester.pump();
    await tester.pump();

    expect(auth.recorder.countOf('signUp'), 1);
    expect(auth.lastSignUpClient, ClientOrigin.volleyref);
  });
}
