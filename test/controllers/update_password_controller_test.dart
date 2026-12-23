import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/controllers/update_password_controller.dart';
import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/validators/auth_validators.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_supabase_helpers.dart';

const _user = AppUser(id: 'user-1', email: 'player@example.com');
const _password = 'new-secret-1';

/// [FakeAuthService] that can hold the password change open until [gate] completes.
class _GatedAuth extends FakeAuthService {
  Completer<Result<void>>? gate;

  @override
  Future<Result<void>> setNewPassword(String newPassword) async {
    recorder.record('setNewPassword', [newPassword]);
    return gate == null ? setNewPasswordResult : gate!.future;
  }
}

/// Lets the broadcast stream deliver queued events to the session.
Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  late _GatedAuth auth;
  late SessionController session;
  late UpdatePasswordController controller;

  setUp(() {
    auth = _GatedAuth();
    session = SessionController(auth);
    controller = UpdatePasswordController(auth, session);
  });

  tearDown(() async {
    controller.dispose();
    session.dispose();
    await auth.close();
  });

  /// Starts the session in recovery state, as the callback does after a recovery link.
  Future<void> startRecovery() async {
    auth.currentUser = _user;
    session.start();
    auth.emit(AuthEvent.passwordRecovery);
    await _flush();
    expect(session.recoveryPending, isTrue);
  }

  group('validation', () {
    test('a short password sets passwordError and makes no call', () async {
      await controller.submit(password: 'short', confirm: 'short');

      expect(controller.passwordError, AuthFieldError.passwordTooShort);
      expect(controller.confirmError, isNull);
      expect(auth.recorder.countOf('setNewPassword'), 0);
    });

    test('an empty password is required', () async {
      await controller.submit(password: '', confirm: '');

      expect(controller.passwordError, AuthFieldError.passwordRequired);
      expect(controller.confirmError, AuthFieldError.confirmRequired);
      expect(auth.recorder.countOf('setNewPassword'), 0);
    });

    test('a confirmation that differs is a mismatch', () async {
      await controller.submit(password: _password, confirm: '$_password!');

      expect(controller.passwordError, isNull);
      expect(controller.confirmError, AuthFieldError.passwordsMismatch);
      expect(auth.recorder.countOf('setNewPassword'), 0);
    });

    test('valid input clears the field errors of an earlier submit', () async {
      await controller.submit(password: 'short', confirm: 'short');
      await controller.submit(password: _password, confirm: _password);

      expect(controller.passwordError, isNull);
      expect(controller.confirmError, isNull);
    });
  });

  group('success', () {
    test('sets the password and marks the controller succeeded', () async {
      await controller.submit(password: _password, confirm: _password);

      expect(controller.succeeded, isTrue);
      expect(controller.linkExpired, isFalse);
      expect(controller.banner, isNull);
      expect(auth.recorder.calls.single.args, [_password]);
    });

    test('clears the recovery flag of the session', () async {
      await startRecovery();

      await controller.submit(password: _password, confirm: _password);

      expect(session.recoveryPending, isFalse);
      expect(session.status, SessionStatus.signedIn);
    });

    test('a submit after success changes nothing', () async {
      await controller.submit(password: _password, confirm: _password);
      await controller.submit(
        password: 'other-password',
        confirm: 'other-password',
      );

      expect(auth.recorder.countOf('setNewPassword'), 1);
    });
  });

  group('client origin (S134)', () {
    test('without a client a success is not a return message', () async {
      await startRecovery();
      await controller.submit(password: _password, confirm: _password);

      expect(controller.client, isNull);
      expect(controller.returnToClient, isFalse);
    });

    test('with volleyref a success is the return message', () async {
      final local = UpdatePasswordController(
        auth,
        session,
        client: ClientOrigin.volleyref,
      );
      await startRecovery();
      await local.submit(password: _password, confirm: _password);

      expect(local.client, ClientOrigin.volleyref);
      expect(local.succeeded, isTrue);
      expect(local.returnToClient, isTrue);
      expect(session.status, SessionStatus.signedIn);
      local.dispose();
    });

    test('with a client a failed change is not a return message', () async {
      final local = UpdatePasswordController(
        auth,
        session,
        client: ClientOrigin.volleyref,
      );
      auth.setNewPasswordResult = err(const Network());
      await local.submit(password: _password, confirm: _password);

      expect(local.returnToClient, isFalse);
      local.dispose();
    });
  });

  group('failures', () {
    test('Validation (no session or rejected link) sets linkExpired', () async {
      auth.setNewPasswordResult = err(
        const Validation({}, 'Auth session missing'),
      );

      await controller.submit(password: _password, confirm: _password);

      expect(controller.linkExpired, isTrue);
      expect(controller.banner, isNull);
      expect(controller.succeeded, isFalse);
    });

    test('Unauthenticated sets linkExpired', () async {
      auth.setNewPasswordResult = err(const Unauthenticated());

      await controller.submit(password: _password, confirm: _password);

      expect(controller.linkExpired, isTrue);
    });

    test('Network sets the network banner and keeps the form usable', () async {
      auth.setNewPasswordResult = err(const Network());

      await controller.submit(password: _password, confirm: _password);

      expect(controller.banner, UpdatePasswordBanner.network);
      expect(controller.linkExpired, isFalse);
      expect(controller.isSubmitting, isFalse);
    });

    test('any other error sets the unknown banner', () async {
      auth.setNewPasswordResult = err(const Forbidden());

      await controller.submit(password: _password, confirm: _password);

      expect(controller.banner, UpdatePasswordBanner.unknown);
    });

    test('a retry clears the banner before the call', () async {
      auth.setNewPasswordResult = err(const Network());
      await controller.submit(password: _password, confirm: _password);

      auth.setNewPasswordResult = okVoid();
      await controller.submit(password: _password, confirm: _password);

      expect(controller.banner, isNull);
      expect(controller.succeeded, isTrue);
    });
  });

  group('submit guard', () {
    test(
      'a second submit while one is in flight makes no second call',
      () async {
        auth.gate = Completer<Result<void>>();

        final first = controller.submit(
          password: _password,
          confirm: _password,
        );
        final second = controller.submit(
          password: _password,
          confirm: _password,
        );
        expect(controller.isSubmitting, isTrue);

        auth.gate!.complete(okVoid());
        await Future.wait([first, second]);

        expect(auth.recorder.countOf('setNewPassword'), 1);
        expect(controller.isSubmitting, isFalse);
        expect(controller.succeeded, isTrue);
      },
    );

    test('completion after dispose does not throw', () async {
      auth.gate = Completer<Result<void>>();
      final local = UpdatePasswordController(auth, session);
      final pending = local.submit(password: _password, confirm: _password);

      local.dispose();
      auth.gate!.complete(okVoid());

      await expectLater(pending, completes);
    });
  });
}
