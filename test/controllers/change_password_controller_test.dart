import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/change_password_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/domain/validators/auth_validators.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_supabase_helpers.dart';

/// [FakeAuthService] that holds the password change open until [gate] completes.
class _GatedAuth extends FakeAuthService {
  final Completer<Result<void>> gate = Completer<Result<void>>();

  @override
  Future<Result<void>> changePassword(
    String oldPassword,
    String newPassword,
  ) async {
    recorder.record('changePassword', [oldPassword, newPassword]);
    return gate.future;
  }
}

void main() {
  late FakeAuthService auth;
  late ChangePasswordController controller;

  setUp(() {
    auth = FakeAuthService();
    controller = ChangePasswordController(auth);
  });

  tearDown(() async {
    controller.dispose();
    await auth.close();
  });

  Future<void> submit({
    String old = 'old-secret',
    String password = 'new-secret-1',
    String? confirm,
  }) => controller.submit(
    oldPassword: old,
    newPassword: password,
    confirm: confirm ?? password,
  );

  group('validation', () {
    test('empty current password is required and makes no call', () async {
      await submit(old: '');

      expect(controller.currentError, AuthFieldError.currentPasswordRequired);
      expect(auth.recorder.countOf('changePassword'), 0);
    });

    test('short new password is too short and makes no call', () async {
      await submit(password: 'short', confirm: 'short');

      expect(controller.passwordError, AuthFieldError.passwordTooShort);
      expect(auth.recorder.countOf('changePassword'), 0);
    });

    test('empty new password is required', () async {
      await submit(password: '', confirm: '');

      expect(controller.passwordError, AuthFieldError.passwordRequired);
      expect(auth.recorder.countOf('changePassword'), 0);
    });

    test('confirmation must equal the new password', () async {
      await submit(confirm: 'new-secret-2');

      expect(controller.confirmError, AuthFieldError.passwordsMismatch);
      expect(auth.recorder.countOf('changePassword'), 0);
    });

    test('empty confirmation is required', () async {
      await submit(confirm: '');

      expect(controller.confirmError, AuthFieldError.confirmRequired);
    });

    test('all errors are reported together', () async {
      await submit(old: '', password: 'a', confirm: 'b');

      expect(controller.currentError, AuthFieldError.currentPasswordRequired);
      expect(controller.passwordError, AuthFieldError.passwordTooShort);
      expect(controller.confirmError, AuthFieldError.passwordsMismatch);
      expect(auth.recorder.countOf('changePassword'), 0);
    });

    test('a valid submit clears earlier field errors', () async {
      await submit(old: '');
      await submit();

      expect(controller.currentError, isNull);
      expect(controller.passwordError, isNull);
      expect(controller.confirmError, isNull);
    });

    test('the current password is passed on as typed', () async {
      await submit(old: ' spaced ');

      expect(auth.recorder.calls.single.args, [' spaced ', 'new-secret-1']);
    });
  });

  test('success sets succeeded and no banner', () async {
    await submit();

    expect(controller.succeeded, isTrue);
    expect(controller.banner, isNull);
    expect(controller.currentWrong, isFalse);
    expect(auth.recorder.countOf('changePassword'), 1);
  });

  test(
    'wrong current password flags the field and bumps the counter',
    () async {
      auth.changePasswordResult = err(
        const Validation({'oldPassword': 'invalid'}, null),
      );
      await submit();

      expect(controller.currentWrong, isTrue);
      expect(controller.currentWrongCount, 1);
      expect(controller.banner, isNull);
      expect(controller.succeeded, isFalse);

      await submit();
      expect(controller.currentWrongCount, 2);
    },
  );

  test(
    'a validation error without oldPassword is the unknown banner',
    () async {
      auth.changePasswordResult = err(const Validation({}, 'policy'));
      await submit();

      expect(controller.currentWrong, isFalse);
      expect(controller.banner, ChangePasswordBanner.unknown);
    },
  );

  test('network failure shows the network banner', () async {
    auth.changePasswordResult = err(const Network());
    await submit();

    expect(controller.banner, ChangePasswordBanner.network);
    expect(controller.succeeded, isFalse);
  });

  test('other failures show the unknown banner', () async {
    auth.changePasswordResult = err(const Unauthenticated());
    await submit();

    expect(controller.banner, ChangePasswordBanner.unknown);
  });

  test('the banner clears on the next submit', () async {
    auth.changePasswordResult = err(const Network());
    await submit();
    auth.changePasswordResult = okVoid();
    await submit();

    expect(controller.banner, isNull);
    expect(controller.succeeded, isTrue);
  });

  test('a second submit while one is in flight makes no second call', () async {
    final gated = _GatedAuth();
    final busy = ChangePasswordController(gated);
    addTearDown(() async {
      busy.dispose();
      await gated.close();
    });

    final first = busy.submit(
      oldPassword: 'old-secret',
      newPassword: 'new-secret-1',
      confirm: 'new-secret-1',
    );
    expect(busy.isSubmitting, isTrue);
    await busy.submit(
      oldPassword: 'old-secret',
      newPassword: 'new-secret-1',
      confirm: 'new-secret-1',
    );
    expect(gated.recorder.countOf('changePassword'), 1);

    gated.gate.complete(okVoid());
    await first;
    expect(busy.isSubmitting, isFalse);
    expect(busy.succeeded, isTrue);
  });

  test('submit after success makes no second call', () async {
    await submit();
    await submit();

    expect(auth.recorder.countOf('changePassword'), 1);
  });

  test('completion after dispose does not notify', () async {
    final gated = _GatedAuth();
    final busy = ChangePasswordController(gated);
    addTearDown(() => gated.close());
    var notified = 0;
    busy.addListener(() => notified++);

    final pending = busy.submit(
      oldPassword: 'old-secret',
      newPassword: 'new-secret-1',
      confirm: 'new-secret-1',
    );
    busy.dispose();
    final before = notified;
    gated.gate.complete(okVoid());

    await expectLater(pending, completes);
    expect(notified, before);
  });
}
