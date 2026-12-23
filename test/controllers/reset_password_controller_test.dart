import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/reset_password_controller.dart';
import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/validators/auth_validators.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_supabase_helpers.dart';

const _email = 'player@example.com';

/// [FakeAuthService] that can hold a reset request open until [gate] completes.
class _GatedAuth extends FakeAuthService {
  Completer<Result<void>>? gate;

  @override
  Future<Result<void>> requestPasswordReset(
    String email, {
    ClientOrigin? client,
  }) async {
    recorder.record('requestPasswordReset', [email]);
    lastResetClient = client;
    return gate == null ? requestPasswordResetResult : gate!.future;
  }
}

void main() {
  late _GatedAuth auth;
  late ResetPasswordController controller;

  setUp(() {
    auth = _GatedAuth();
    controller = ResetPasswordController(auth);
  });

  tearDown(() async {
    controller.dispose();
    await auth.close();
  });

  group('client origin (S134)', () {
    test('no client is passed on (plain flow)', () async {
      await controller.submit(_email);

      expect(auth.lastResetClient, isNull);
      expect(controller.sent, isTrue);
    });

    test('a constructed client is passed to the reset call', () async {
      final local = ResetPasswordController(
        auth,
        client: ClientOrigin.volleyref,
      );
      await local.submit(_email);

      expect(auth.lastResetClient, ClientOrigin.volleyref);
      expect(local.sent, isTrue);
      local.dispose();
    });
  });

  group('validation', () {
    test('invalid email sets emailError and makes no service call', () async {
      await controller.submit('not-an-email');

      expect(controller.emailError, AuthFieldError.emailInvalid);
      expect(auth.recorder.countOf('requestPasswordReset'), 0);
      expect(controller.sent, isFalse);
    });

    test('empty email is required and makes no service call', () async {
      await controller.submit('   ');

      expect(controller.emailError, AuthFieldError.emailRequired);
      expect(auth.recorder.countOf('requestPasswordReset'), 0);
    });

    test('the email is trimmed before validation and the call', () async {
      await controller.submit('  $_email  ');

      expect(controller.emailError, isNull);
      expect(auth.recorder.calls.single.args, [_email]);
    });

    test('a new valid submit clears the previous email error', () async {
      await controller.submit('bad');
      await controller.submit(_email);

      expect(controller.emailError, isNull);
    });
  });

  group('submit', () {
    test('success sets sent and no banner', () async {
      await controller.submit(_email);

      expect(controller.sent, isTrue);
      expect(controller.banner, isNull);
      expect(controller.isSubmitting, isFalse);
      expect(auth.recorder.calls.single.args, [_email]);
    });

    test('a network error shows the network banner and is not sent', () async {
      auth.requestPasswordResetResult = err(const Network());

      await controller.submit(_email);

      expect(controller.banner, ResetBanner.network);
      expect(controller.sent, isFalse);
      expect(controller.isSubmitting, isFalse);
    });

    test('any other error shows the unknown banner', () async {
      auth.requestPasswordResetResult = err(const Unknown('boom'));

      await controller.submit(_email);

      expect(controller.banner, ResetBanner.unknown);
      expect(controller.sent, isFalse);
    });

    test('a new submit after a failure clears the banner', () async {
      auth.requestPasswordResetResult = err(const Network());
      await controller.submit(_email);
      auth.requestPasswordResetResult = okVoid();
      await controller.submit(_email);

      expect(controller.banner, isNull);
      expect(controller.sent, isTrue);
    });

    test('a second submit while one is in flight is ignored', () async {
      auth.gate = Completer<Result<void>>();
      final first = controller.submit(_email);
      expect(controller.isSubmitting, isTrue);

      await controller.submit(_email);
      expect(auth.recorder.countOf('requestPasswordReset'), 1);

      auth.gate!.complete(okVoid());
      await first;
      expect(controller.sent, isTrue);
    });

    test('a submit after success is ignored', () async {
      await controller.submit(_email);
      await controller.submit(_email);

      expect(auth.recorder.countOf('requestPasswordReset'), 1);
    });

    test('does not throw when the request completes after dispose', () async {
      final local = ResetPasswordController(auth);
      auth.gate = Completer<Result<void>>();
      final pending = local.submit(_email);
      local.dispose();

      auth.gate!.complete(okVoid());
      await pending;

      expect(auth.recorder.countOf('requestPasswordReset'), 1);
    });
  });
}
