import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/auth_callback_controller.dart';
import 'package:game_grid/controllers/login_controller.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';

import '../fakes/fake_auth_service.dart';

const _user = AppUser(id: 'user-1', email: 'player@example.com');
const _short = Duration(milliseconds: 20);

/// Lets the stream deliver queued events and the zero-length settle timer run.
Future<void> _flush() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  late FakeAuthService auth;
  late SessionController session;
  AuthCallbackController? controller;

  setUp(() {
    auth = FakeAuthService();
    session = SessionController(auth);
  });

  tearDown(() async {
    controller?.dispose();
    controller = null;
    session.dispose();
    await auth.close();
  });

  AuthCallbackController create(String location, {Duration timeout = _short}) {
    return controller = AuthCallbackController(
      session,
      uri: Uri.parse(location),
      timeout: timeout,
    );
  }

  group('provider errors', () {
    test('error_description in the query fails at once', () {
      final c = create(
        '/auth/callback?error=access_denied&error_description=Link+is+invalid',
      );
      c.start();

      expect(c.outcome, AuthCallbackOutcome.failed);
      expect(c.errorDescription, 'Link is invalid');
    });

    test('error_description in the fragment (implicit flow) is read too', () {
      final c = create(
        '/auth/callback#error=access_denied&error_description=Expired',
      );
      c.start();

      expect(c.outcome, AuthCallbackOutcome.failed);
      expect(c.errorDescription, 'Expired');
    });

    test('an error without a description has no text', () {
      final c = create('/auth/callback?error=otp_expired');
      c.start();

      expect(c.outcome, AuthCallbackOutcome.failed);
      expect(c.errorDescription, isNull);
    });

    test('the description is trimmed and clipped to the login limit', () {
      final long = 'x' * (maxExternalErrorLength + 50);
      final c = create('/auth/callback?error=e&error_description=  $long  ');
      c.start();

      expect(c.errorDescription, 'x' * maxExternalErrorLength);
    });

    test('an error wins over a session that is already signed in', () {
      auth.currentUser = _user;
      session.start();
      final c = create('/auth/callback?type=recovery&error=access_denied');
      c.start();

      expect(c.outcome, AuthCallbackOutcome.failed);
    });

    test('a malformed escape in the query does not throw', () {
      final c = create('/auth/callback?error=%E0');
      expect(() => c.start(), returnsNormally);
    });
  });

  group('client origin (S134)', () {
    test('a volleyref client is read from the query', () {
      final c = create('/auth/callback?client=volleyref&type=signup');
      expect(c.client, ClientOrigin.volleyref);
    });

    test('a missing or unknown client is null', () {
      expect(create('/auth/callback').client, isNull);
      expect(create('/auth/callback?client=unknown').client, isNull);
      expect(create('/auth/callback?client=').client, isNull);
    });

    test(
      'verification with a client returns to the client, no redirect',
      () async {
        auth.currentUser = _user;
        session.start();
        final c = create('/auth/callback?client=volleyref&type=signup');
        c.start();
        await _flush();

        expect(c.outcome, AuthCallbackOutcome.returnToClient);
      },
    );

    test('verification with a client waits for the session first', () async {
      session.start();
      final c = create(
        '/auth/callback?client=volleyref&type=signup',
        timeout: const Duration(seconds: 5),
      );
      c.start();
      expect(c.outcome, isNull);

      auth.currentUser = _user;
      auth.emit(AuthEvent.signedIn);
      await _flush();

      expect(c.outcome, AuthCallbackOutcome.returnToClient);
    });

    test('recovery with a client still goes to recovery', () {
      auth.currentUser = _user;
      session.start();
      final c = create('/auth/callback?client=volleyref&type=recovery');
      c.start();

      expect(c.outcome, AuthCallbackOutcome.recovery);
      expect(c.client, ClientOrigin.volleyref);
    });

    test('a provider error with a client still fails', () {
      final c = create('/auth/callback?client=volleyref&error=access_denied');
      c.start();

      expect(c.outcome, AuthCallbackOutcome.failed);
    });

    test('no client: a verification still goes to the dashboard', () async {
      auth.currentUser = _user;
      session.start();
      final c = create('/auth/callback?type=signup');
      c.start();
      await _flush();

      expect(c.outcome, AuthCallbackOutcome.dashboard);
    });
  });

  group('session outcomes', () {
    test('type=recovery with a session at start goes to recovery', () {
      auth.currentUser = _user;
      session.start();
      final c = create('/auth/callback?type=recovery');
      c.start();

      expect(c.outcome, AuthCallbackOutcome.recovery);
    });

    test(
      'type=recovery waits, then goes to recovery on the recovery event',
      () async {
        session.start();
        final c = create(
          '/auth/callback?type=recovery',
          timeout: const Duration(seconds: 5),
        );
        c.start();
        expect(c.outcome, isNull);

        auth.currentUser = _user;
        auth.emit(AuthEvent.passwordRecovery);
        await _flush();

        expect(c.outcome, AuthCallbackOutcome.recovery);
      },
    );

    test('signup with a session goes to the dashboard', () async {
      session.start();
      final c = create(
        '/auth/callback?type=signup',
        timeout: const Duration(seconds: 5),
      );
      c.start();

      auth.currentUser = _user;
      auth.emit(AuthEvent.signedIn);
      await _flush();

      expect(c.outcome, AuthCallbackOutcome.dashboard);
    });

    test(
      'a link without type and with a session goes to the dashboard',
      () async {
        auth.currentUser = _user;
        session.start();
        final c = create('/auth/callback');
        c.start();
        await _flush();

        expect(c.outcome, AuthCallbackOutcome.dashboard);
      },
    );

    test(
      'no type but recoveryPending (stripped web URL) goes to recovery',
      () async {
        session.start();
        final c = create('/auth/callback', timeout: const Duration(seconds: 5));
        c.start();

        auth.currentUser = _user;
        auth.emit(AuthEvent.passwordRecovery);
        await _flush();

        expect(c.outcome, AuthCallbackOutcome.recovery);
      },
    );

    test(
      'stripped URL with a plain signedIn (no recovery) goes to the dashboard',
      () async {
        auth.currentUser = _user;
        session.start();
        final c = create('/auth/callback');
        c.start();

        expect(
          c.outcome,
          isNull,
          reason: 'decided on the settle timer, not at once',
        );
        await _flush();

        expect(c.outcome, AuthCallbackOutcome.dashboard);
      },
    );

    test(
      'replay order signedIn then passwordRecovery goes to recovery',
      () async {
        session.start();
        final c = create('/auth/callback', timeout: const Duration(seconds: 5));
        c.start();

        auth.currentUser = _user;
        auth.emit(AuthEvent.signedIn);
        auth.emit(AuthEvent.passwordRecovery);
        await _flush();

        expect(c.outcome, AuthCallbackOutcome.recovery);
      },
    );

    test('signed out after the status was unknown fails', () async {
      session.start();
      final c = create(
        '/auth/callback?type=recovery',
        timeout: const Duration(seconds: 5),
      );
      c.start();
      expect(c.outcome, isNull);

      auth.emit(AuthEvent.signedOut);
      await _flush();

      expect(c.outcome, AuthCallbackOutcome.failed);
      expect(c.errorDescription, isNull);
    });

    test('no session before the timeout fails', () async {
      session.start();
      final c = create('/auth/callback?type=recovery');
      c.start();

      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(c.outcome, AuthCallbackOutcome.failed);
    });
  });

  group('deciding once', () {
    test('the outcome is not changed by later session events', () async {
      auth.currentUser = _user;
      session.start();
      final c = create('/auth/callback?type=recovery');
      var notified = 0;
      c.addListener(() => notified++);
      c.start();

      auth.emit(AuthEvent.signedOut);
      await _flush();

      expect(c.outcome, AuthCallbackOutcome.recovery);
      expect(notified, 1);
    });

    test('the timeout does not fire after the outcome is decided', () async {
      auth.currentUser = _user;
      session.start();
      final c = create(
        '/auth/callback',
        timeout: const Duration(milliseconds: 10),
      );
      c.start();

      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(c.outcome, AuthCallbackOutcome.dashboard);
    });

    test('dispose stops waiting: no outcome after dispose', () async {
      session.start();
      final c = create('/auth/callback?type=recovery');
      c.start();
      c.dispose();
      controller = null;

      auth.currentUser = _user;
      auth.emit(AuthEvent.signedIn);
      await _flush();
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(c.outcome, isNull);
    });
  });
}
