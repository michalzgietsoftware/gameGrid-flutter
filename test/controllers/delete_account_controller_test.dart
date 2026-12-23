import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/delete_account_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/domain/result.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_supabase_helpers.dart';

void main() {
  late FakeAuthService auth;
  late DeleteAccountController controller;

  setUp(() {
    auth = FakeAuthService();
    controller = DeleteAccountController(auth);
  });

  /// Fills the form so the submit is allowed.
  void fill({String password = 'secret-pass'}) {
    controller
      ..setPassword(password)
      ..setConfirmed(true);
  }

  group('canSubmit and the no-op submit', () {
    test('needs a password and the checkbox', () {
      expect(controller.canSubmit, isFalse);
      controller.setPassword('pw');
      expect(controller.canSubmit, isFalse);
      controller.setConfirmed(true);
      expect(controller.canSubmit, isTrue);
      controller.setPassword('');
      expect(controller.canSubmit, isFalse);
    });

    test('submit does nothing without a password or the checkbox', () async {
      controller.setPassword('pw');
      await controller.submit();
      controller.setPassword('');
      controller.setConfirmed(true);
      await controller.submit();

      expect(auth.recorder.countOf('deleteAccount'), 0);
      expect(controller.state, DeleteAccountState.idle);
    });
  });

  test('a success moves to deleted with one call and the password', () async {
    fill();

    await controller.submit();

    expect(auth.recorder.countOf('deleteAccount'), 1);
    expect(auth.recorder.calls.first.args, ['secret-pass']);
    expect(controller.state, DeleteAccountState.deleted);
    expect(controller.canSubmit, isFalse);
  });

  test('a success notifies deleted first, then signs out locally', () async {
    fill();
    final seen = <DeleteAccountState>[];
    controller.addListener(() => seen.add(controller.state));

    await controller.submit();

    expect(auth.recorder.calls.map((c) => c.method).toList(), [
      'deleteAccount',
      'signOut',
    ]);
    expect(seen.last, DeleteAccountState.deleted);
  });

  test('a failed local sign-out after the deletion keeps deleted', () async {
    auth.signOutResult = Err(Unknown(StateError('no session')));
    fill();

    await controller.submit();

    expect(controller.state, DeleteAccountState.deleted);
    expect(controller.failure, isNull);
  });

  test('a wrong password is wrongPassword and nothing else', () async {
    auth.deleteAccountResult = const Err(
      Validation({'password': 'invalid'}, null),
    );
    fill();

    await controller.submit();

    expect(controller.state, DeleteAccountState.wrongPassword);
    expect(controller.failure, isNull);
    expect(controller.canSubmit, isTrue);
  });

  test('a rate limit is rateLimited', () async {
    auth.deleteAccountResult = const Err(Conflict(ConflictKind.rateLimited));
    fill();

    await controller.submit();

    expect(controller.state, DeleteAccountState.rateLimited);
  });

  test('a network failure is failed and keeps the error', () async {
    auth.deleteAccountResult = const Err(Network());
    fill();

    await controller.submit();

    expect(controller.state, DeleteAccountState.failed);
    expect(controller.failure, isA<Network>());
  });

  test('a forbidden answer (anonymous account) is a generic failed', () async {
    auth.deleteAccountResult = const Err(Forbidden());
    fill();

    await controller.submit();

    expect(controller.state, DeleteAccountState.failed);
    expect(controller.failure, isA<Forbidden>());
  });

  test('busy while the request is in flight and no second call', () async {
    auth.deleteAccountResult = okVoid();
    fill();

    final first = controller.submit();
    expect(controller.state, DeleteAccountState.busy);
    expect(controller.canSubmit, isFalse);
    await controller.submit();
    await first;

    expect(auth.recorder.countOf('deleteAccount'), 1);
    expect(controller.state, DeleteAccountState.deleted);
  });

  test('a retry after a wrong password calls the service again', () async {
    auth.deleteAccountResult = const Err(
      Validation({'password': 'invalid'}, null),
    );
    fill(password: 'wrong');
    await controller.submit();

    auth.deleteAccountResult = okVoid();
    controller.setPassword('right');
    await controller.submit();

    expect(auth.recorder.countOf('deleteAccount'), 2);
    expect(controller.state, DeleteAccountState.deleted);
  });

  test('the client origin is kept for the page', () {
    final withClient = DeleteAccountController(
      auth,
      client: ClientOrigin.volleyref,
    );
    expect(withClient.client, ClientOrigin.volleyref);
    expect(controller.client, isNull);
  });

  test('no notify after dispose', () async {
    fill();
    controller.dispose();
    // Completing after dispose must not throw.
    await controller.submit();
  });
}
