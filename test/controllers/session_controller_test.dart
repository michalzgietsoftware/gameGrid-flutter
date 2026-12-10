import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_supabase_helpers.dart';

const _user = AppUser(id: 'user-1', email: 'player@example.com');

/// Lets the broadcast stream deliver queued events to the controller.
Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeAuthService auth;
  late SessionController session;

  setUp(() {
    auth = FakeAuthService();
    session = SessionController(auth);
  });

  tearDown(() async {
    await auth.close();
  });

  test('status is unknown before start and before any event', () {
    expect(session.status, SessionStatus.unknown);
    expect(session.user, isNull);
    expect(session.recoveryPending, isFalse);
  });

  test('unknown -> signedIn -> signedOut follows the auth events', () async {
    session.start();
    expect(session.status, SessionStatus.unknown);

    auth.currentUser = _user;
    auth.emit(AuthEvent.signedIn);
    await _flush();
    expect(session.status, SessionStatus.signedIn);
    expect(session.user, _user);

    auth.currentUser = null;
    auth.emit(AuthEvent.signedOut);
    await _flush();
    expect(session.status, SessionStatus.signedOut);
    expect(session.user, isNull);
    session.dispose();
  });

  test('start with a stored user is signedIn at once', () {
    auth.currentUser = _user;

    session.start();

    expect(session.status, SessionStatus.signedIn);
    expect(session.user, _user);
    session.dispose();
  });

  test(
    'passwordRecovery sets recoveryPending and keeps the user signed in',
    () async {
      auth.currentUser = _user;
      session.start();

      auth.emit(AuthEvent.passwordRecovery);
      await _flush();

      expect(session.recoveryPending, isTrue);
      expect(session.status, SessionStatus.signedIn);
      session.dispose();
    },
  );

  test('clearRecoveryPending clears the flag and notifies once', () async {
    auth.currentUser = _user;
    session.start();
    auth.emit(AuthEvent.passwordRecovery);
    await _flush();
    var notified = 0;
    session.addListener(() => notified++);

    session.clearRecoveryPending();
    session.clearRecoveryPending();

    expect(session.recoveryPending, isFalse);
    expect(notified, 1);
    session.dispose();
  });

  test('signedOut clears recoveryPending', () async {
    auth.currentUser = _user;
    session.start();
    auth.emit(AuthEvent.passwordRecovery);
    await _flush();

    auth.currentUser = null;
    auth.emit(AuthEvent.signedOut);
    await _flush();

    expect(session.recoveryPending, isFalse);
    session.dispose();
  });

  test('tokenRefreshed refreshes the user', () async {
    auth.currentUser = _user;
    session.start();
    const refreshed = AppUser(id: 'user-1', email: 'new@example.com');
    auth.currentUser = refreshed;

    auth.emit(AuthEvent.tokenRefreshed);
    await _flush();

    expect(session.user, refreshed);
    expect(session.status, SessionStatus.signedIn);
    session.dispose();
  });

  test('notifies only on real changes', () async {
    session.start();
    var notified = 0;
    session.addListener(() => notified++);

    auth.emit(AuthEvent.signedOut);
    await _flush();
    expect(notified, 1);

    auth.emit(AuthEvent.signedOut);
    await _flush();
    expect(notified, 1);
    session.dispose();
  });

  test('signOut delegates to the service', () async {
    await session.signOut();

    expect(auth.recorder.countOf('signOut'), 1);
  });

  test(
    'a successful signOut applies signedOut at once, before any event',
    () async {
      auth.currentUser = _user;
      session.start();
      expect(session.status, SessionStatus.signedIn);

      final result = await session.signOut();

      expect(result, isA<Ok<void>>());
      expect(session.status, SessionStatus.signedOut);
      expect(session.user, isNull);
    },
  );

  test('a failed signOut keeps the session and returns the error', () async {
    auth.currentUser = _user;
    session.start();
    auth.signOutResult = err<void>(const Network());

    final result = await session.signOut();

    expect(result, isA<Err<void>>());
    expect(session.status, SessionStatus.signedIn);
    expect(session.user, _user);
  });

  test('clearRecoveryPending after dispose does not notify or throw', () async {
    auth.currentUser = _user;
    session.start();
    auth.emit(AuthEvent.passwordRecovery);
    await _flush();
    session.dispose();

    expect(() => session.clearRecoveryPending(), returnsNormally);
    expect(session.recoveryPending, isTrue);
  });

  test('dispose cancels the event subscription', () {
    final other = SessionController(auth);
    other.start();
    expect(auth.hasListener, isTrue);

    other.dispose();

    expect(auth.hasListener, isFalse);
  });
}
