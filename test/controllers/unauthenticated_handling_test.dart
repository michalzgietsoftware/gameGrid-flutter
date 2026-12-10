import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/pages/auth/login_page.dart';
import 'package:game_grid/router/auth_guard.dart';
import 'package:game_grid/router/routes.dart';
import 'package:game_grid/services/supabase_provider.dart';

import '../fakes/fake_auth_service.dart';
import '../fakes/fake_preferences_service.dart';
import '../helpers/pump_router.dart';
import '../helpers/test_dependencies.dart';

void main() {
  group('Unauthenticated from a service (S52)', () {
    late FakeAuthService auth;
    late SessionController session;
    late SupabaseProvider provider;

    setUp(() {
      auth = FakeAuthService()
        ..currentUser = const AppUser(
          id: 'user-1',
          email: 'player@example.com',
        );
      session = SessionController(auth)..start();
      provider = SupabaseProvider()..onUnauthenticated = session.expire;
    });

    test('signs out once, even when several services fail at once', () async {
      expect(session.status, SessionStatus.signedIn);

      await Future.wait([
        Future(() => provider.report(const Unauthenticated())),
        Future(() => provider.report(const Unauthenticated())),
        Future(() => provider.report(const Unauthenticated())),
      ]);
      await Future<void>.delayed(Duration.zero);

      expect(auth.recorder.countOf('signOut'), 1);
      expect(session.status, SessionStatus.signedOut);
      expect(session.sessionExpired, isTrue);
    });

    test('a failed sign-out request still ends the local session', () async {
      auth.signOutResult = const Err<void>(Unknown('network'));
      await session.expire();
      expect(session.status, SessionStatus.signedOut);
      expect(session.sessionExpired, isTrue);
    });

    test('other errors are returned unchanged and do not sign out', () {
      final error = provider.report(const Network());
      expect(error, isA<Network>());
      expect(auth.recorder.countOf('signOut'), 0);
      expect(session.status, SessionStatus.signedIn);
    });

    test('a manual sign-out clears the expired reason', () async {
      await session.expire();
      auth.currentUser = const AppUser(id: 'user-2', email: 'x@example.com');
      auth.emit(AuthEvent.signedIn);
      await Future<void>.delayed(Duration.zero);
      expect(session.sessionExpired, isFalse);
      await session.signOut();
      expect(session.sessionExpired, isFalse);
    });

    test('the guard keeps the return path after expiry', () async {
      await session.expire();
      final target = authRedirect(
        session.status,
        Uri.parse('/leagues/abc?tab=schedule'),
        const FeatureFlags.allOn(),
        recoveryPending: session.recoveryPending,
      );
      expect(
        target,
        '${Routes.login}?${Routes.redirectQuery}=${Uri.encodeComponent('/leagues/abc?tab=schedule')}',
      );
    });

    testWidgets('the login page shows the expired reason', (tester) async {
      final deps = fakeDependencies(
        preferences: FakePreferencesService(),
        flags: const FeatureFlags.allOn(),
        buildInfo: const BuildInfo(version: 'v', envName: 'local'),
      );
      final fakeAuth = deps.auth as FakeAuthService;
      fakeAuth.currentUser = const AppUser(
        id: 'user-1',
        email: 'a@example.com',
      );
      deps.session.start();
      await deps.session.expire();

      await pumpTestRouter(
        tester,
        deps: deps,
        location: Routes.login,
        routes: [
          GoRoute(path: Routes.login, builder: (c, s) => const LoginPage()),
        ],
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Your session has expired. Please sign in again.'),
        findsOneWidget,
      );
    });
  });
}
