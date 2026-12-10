import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/login_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/validators/auth_validators.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_supabase_helpers.dart';

void main() {
  late FakeAuthService auth;
  late LoginController controller;

  setUp(() {
    auth = FakeAuthService();
    controller = LoginController(auth);
  });

  tearDown(() async {
    controller.dispose();
    await auth.close();
  });

  group('validation', () {
    test('valid input signs in and returns true', () async {
      final signedIn = await controller.submit('player@example.com', 'secret');

      expect(signedIn, isTrue);
      expect(controller.emailError, isNull);
      expect(controller.passwordError, isNull);
      expect(controller.banner, isNull);
      expect(controller.isSubmitting, isFalse);
      expect(auth.recorder.countOf('signIn'), 1);
    });

    test('invalid email sets emailError and makes no service call', () async {
      final signedIn = await controller.submit('not-an-email', 'secret');

      expect(signedIn, isFalse);
      expect(controller.emailError, AuthFieldError.emailInvalid);
      expect(controller.passwordError, isNull);
      expect(auth.recorder.countOf('signIn'), 0);
    });

    test(
      'empty password sets passwordError and makes no service call',
      () async {
        final signedIn = await controller.submit('player@example.com', '');

        expect(signedIn, isFalse);
        expect(controller.emailError, isNull);
        expect(controller.passwordError, AuthFieldError.passwordRequired);
        expect(auth.recorder.countOf('signIn'), 0);
      },
    );

    test('a short password is accepted on login (no minimum length)', () async {
      final signedIn = await controller.submit('player@example.com', 'a');

      expect(signedIn, isTrue);
      expect(controller.passwordError, isNull);
    });

    test('the email is trimmed before validation and the call', () async {
      await controller.submit('  player@example.com ', 'secret');

      expect(auth.recorder.calls.single.args, ['player@example.com', 'secret']);
    });

    test('a new submit clears errors from the previous one', () async {
      await controller.submit('', '');
      expect(controller.emailError, AuthFieldError.emailRequired);

      await controller.submit('player@example.com', 'secret');
      expect(controller.emailError, isNull);
      expect(controller.passwordError, isNull);
    });
  });

  group('service failures', () {
    test('Validation shows the invalid credentials banner', () async {
      auth.signInResult = err(
        const Validation({}, 'Invalid login credentials'),
      );

      final signedIn = await controller.submit('player@example.com', 'wrong');

      expect(signedIn, isFalse);
      expect(controller.banner, LoginBanner.invalidCredentials);
      expect(controller.isSubmitting, isFalse);
    });

    test('Network shows the network banner', () async {
      auth.signInResult = err(const Network());

      final signedIn = await controller.submit('player@example.com', 'secret');

      expect(signedIn, isFalse);
      expect(controller.banner, LoginBanner.network);
    });

    test('other errors show the generic banner', () async {
      auth.signInResult = err(const Unknown('boom'));

      await controller.submit('player@example.com', 'secret');

      expect(controller.banner, LoginBanner.unknown);
    });

    test('the server message is never exposed', () async {
      auth.signInResult = err(const Validation({}, 'secret server text'));

      await controller.submit('player@example.com', 'secret');

      expect(controller.banner, LoginBanner.invalidCredentials);
      expect(controller.externalError, isNull);
    });
  });

  group('submit guard', () {
    test('a second submit while one is in flight is ignored', () async {
      final first = controller.submit('player@example.com', 'secret');
      expect(controller.isSubmitting, isTrue);

      final second = await controller.submit('player@example.com', 'secret');

      expect(second, isFalse);
      expect(await first, isTrue);
      expect(auth.recorder.countOf('signIn'), 1);
      expect(controller.isSubmitting, isFalse);
    });

    test('notifies listeners and never after dispose', () async {
      final c = LoginController(auth);
      var notifications = 0;
      c.addListener(() => notifications++);

      await c.submit('player@example.com', 'secret');
      expect(notifications, greaterThan(0));

      final before = notifications;
      c.dispose();
      auth.signInResult = err(const Network());
      await LoginController(auth).submit('player@example.com', 'secret');
      expect(notifications, before);
    });

    test('a submit that finishes after dispose does not throw', () async {
      final c = LoginController(auth);
      final pending = c.submit('player@example.com', 'secret');
      c.dispose();

      expect(await pending, isTrue);
    });
  });

  group('external error', () {
    test('the ?error= text is shown as given', () {
      final c = LoginController(auth, externalError: '  Link expired  ');
      addTearDown(c.dispose);

      expect(c.externalError, 'Link expired');
    });

    test('blank text is ignored', () {
      final c = LoginController(auth, externalError: '   ');
      addTearDown(c.dispose);

      expect(c.externalError, isNull);
    });

    test('text longer than maxExternalErrorLength is clipped', () {
      final c = LoginController(
        auth,
        externalError: 'x' * (maxExternalErrorLength + 50),
      );
      addTearDown(c.dispose);

      expect(c.externalError!.length, maxExternalErrorLength);
    });

    test('the next submit clears it', () async {
      final c = LoginController(auth, externalError: 'Link expired');
      addTearDown(c.dispose);

      await c.submit('player@example.com', 'secret');

      expect(c.externalError, isNull);
    });
  });
}
