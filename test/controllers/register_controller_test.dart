import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/register_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/validators/auth_validators.dart';
import 'package:game_grid/models/auth_models.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_supabase_helpers.dart';

const _email = 'player@example.com';
const _password = 'secret123';

/// [FakeAuthService] that can hold a sign-up open until [gate] completes.
class _GatedAuth extends FakeAuthService {
  Completer<Result<RegistrationOutcome>>? gate;

  @override
  Future<Result<RegistrationOutcome>> signUp(
    String email,
    String password, {
    ClientOrigin? client,
  }) async {
    recorder.record('signUp', [email, password]);
    lastSignUpClient = client;
    return gate == null ? signUpResult : gate!.future;
  }
}

void main() {
  late _GatedAuth auth;
  late RegisterController controller;

  setUp(() {
    auth = _GatedAuth();
    controller = RegisterController(auth);
  });

  tearDown(() async {
    controller.dispose();
    await auth.close();
  });

  Future<void> submit({
    String email = _email,
    String password = _password,
    String? confirm,
  }) => controller.submit(
    email: email,
    password: password,
    confirm: confirm ?? password,
  );

  group('client origin (S134)', () {
    test('no client: the plain sign-up gets no client', () async {
      await submit();

      expect(auth.recorder.countOf('signUp'), 1);
      expect(auth.lastSignUpClient, isNull);
      expect(controller.succeeded, isTrue);
    });

    test('an unknown client parses to null, so no client is passed', () async {
      final local = RegisterController(
        auth,
        client: ClientOrigin.parse('unknown'),
      );
      await local.submit(
        email: _email,
        password: _password,
        confirm: _password,
      );

      expect(auth.lastSignUpClient, isNull);
      expect(local.succeeded, isTrue);
      local.dispose();
    });

    test('volleyref is passed to the sign-up call', () async {
      final local = RegisterController(auth, client: ClientOrigin.volleyref);
      await local.submit(
        email: _email,
        password: _password,
        confirm: _password,
      );

      expect(auth.lastSignUpClient, ClientOrigin.volleyref);
      expect(local.succeeded, isTrue);
      local.dispose();
    });
  });

  group('validation', () {
    test('invalid email sets emailError and makes no service call', () async {
      await submit(email: 'not-an-email');

      expect(controller.emailError, AuthFieldError.emailInvalid);
      expect(auth.recorder.countOf('signUp'), 0);
    });

    test('empty email is required', () async {
      await submit(email: '  ');

      expect(controller.emailError, AuthFieldError.emailRequired);
    });

    test('empty password is required, not too short', () async {
      await submit(password: '', confirm: '');

      expect(controller.passwordError, AuthFieldError.passwordRequired);
      expect(controller.confirmError, AuthFieldError.confirmRequired);
      expect(auth.recorder.countOf('signUp'), 0);
    });

    test('a 7-character password is too short', () async {
      await submit(password: '1234567', confirm: '1234567');

      expect(controller.passwordError, AuthFieldError.passwordTooShort);
      expect(controller.confirmError, isNull);
      expect(auth.recorder.countOf('signUp'), 0);
    });

    test('an 8-character password passes the length rule', () async {
      await submit(password: '12345678', confirm: '12345678');

      expect(controller.passwordError, isNull);
      expect(auth.recorder.countOf('signUp'), 1);
    });

    test('a different confirmation is a mismatch', () async {
      await submit(confirm: 'secret124');

      expect(controller.passwordError, isNull);
      expect(controller.confirmError, AuthFieldError.passwordsMismatch);
      expect(auth.recorder.countOf('signUp'), 0);
    });

    test('all errors are reported at once, in field order', () async {
      await submit(email: 'bad', password: 'a', confirm: 'b');

      expect(controller.emailError, AuthFieldError.emailInvalid);
      expect(controller.passwordError, AuthFieldError.passwordTooShort);
      expect(controller.confirmError, AuthFieldError.passwordsMismatch);
    });

    test('a new submit clears errors from the previous one', () async {
      await submit(email: 'bad');
      await submit();

      expect(controller.emailError, isNull);
      expect(controller.passwordError, isNull);
      expect(controller.confirmError, isNull);
    });

    test('the email is trimmed before validation and the call', () async {
      await submit(email: '  $_email  ');

      expect(auth.recorder.calls.single.args, [_email, _password]);
    });
  });

  group('outcomes', () {
    test('verification needed ends in succeeded with the email', () async {
      auth.signUpResult = ok(RegistrationOutcome.needsEmailVerification);

      await submit(email: ' $_email ');

      expect(controller.succeeded, isTrue);
      expect(controller.submittedEmail, _email);
      expect(controller.banner, isNull);
      expect(controller.isSubmitting, isFalse);
    });

    test(
      'signed in also ends in succeeded (no automatic navigation)',
      () async {
        auth.signUpResult = ok(RegistrationOutcome.signedIn);

        await submit();

        expect(controller.succeeded, isTrue);
      },
    );

    test('duplicate email shows the emailAlreadyRegistered banner', () async {
      auth.signUpResult = err(
        const Conflict(ConflictKind.emailAlreadyRegistered),
      );

      await submit();

      expect(controller.succeeded, isFalse);
      expect(controller.submittedEmail, isNull);
      expect(controller.banner, RegisterBanner.emailAlreadyRegistered);
      expect(controller.isSubmitting, isFalse);
    });

    test('network failure shows the network banner', () async {
      auth.signUpResult = err(const Network());

      await submit();

      expect(controller.banner, RegisterBanner.network);
      expect(controller.succeeded, isFalse);
    });

    test('any other failure shows the unknown banner', () async {
      auth.signUpResult = err(const Validation({}, 'Password is too weak'));

      await submit();

      expect(controller.banner, RegisterBanner.unknown);
      expect(controller.succeeded, isFalse);
    });

    test('a later submit clears the previous banner', () async {
      auth.signUpResult = err(const Network());
      await submit();
      expect(controller.banner, RegisterBanner.network);

      auth.signUpResult = ok(RegistrationOutcome.needsEmailVerification);
      await submit();

      expect(controller.banner, isNull);
      expect(controller.succeeded, isTrue);
    });
  });

  group('submit guard', () {
    test('a second submit while one is in flight is ignored', () async {
      auth.gate = Completer<Result<RegistrationOutcome>>();
      final first = submit();
      expect(controller.isSubmitting, isTrue);

      await submit();
      expect(auth.recorder.countOf('signUp'), 1);

      auth.gate!.complete(ok(RegistrationOutcome.needsEmailVerification));
      await first;
      expect(controller.succeeded, isTrue);
      expect(controller.isSubmitting, isFalse);
    });

    test('a submit after success makes no further call', () async {
      await submit();
      await submit();

      expect(auth.recorder.countOf('signUp'), 1);
    });

    test('notifies listeners and never after dispose', () async {
      final c = RegisterController(auth);
      var notifications = 0;
      c.addListener(() => notifications++);
      auth.signUpResult = err(const Network());

      await c.submit(email: _email, password: _password, confirm: _password);
      expect(notifications, greaterThan(0));

      final before = notifications;
      c.dispose();
      auth.signUpResult = ok(RegistrationOutcome.signedIn);
      await RegisterController(auth)
          .submit(email: _email, password: _password, confirm: _password);
      expect(notifications, before);
    });

    test('a submit that finishes after dispose does not throw', () async {
      final c = RegisterController(auth);
      auth.gate = Completer<Result<RegistrationOutcome>>();
      final pending = c.submit(
        email: _email,
        password: _password,
        confirm: _password,
      );
      c.dispose();

      auth.gate!.complete(ok(RegistrationOutcome.signedIn));
      await pending;
    });
  });
}
