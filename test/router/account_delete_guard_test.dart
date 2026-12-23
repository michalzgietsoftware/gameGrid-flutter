import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/router/auth_guard.dart';
import 'package:game_grid/router/routes.dart';

const _allOn = FeatureFlags.allOn();

/// The account deletion route is signed-in only (S134). A client origin survives the login detour.
void main() {
  test(
    'signed out on /account/delete goes to login with the path and query',
    () {
      final result = authRedirect(
        SessionStatus.signedOut,
        Uri.parse('/account/delete?client=volleyref'),
        _allOn,
      );
      expect(
        result,
        '/login?redirect=%2Faccount%2Fdelete%3Fclient%3Dvolleyref',
      );
    },
  );

  test('signed out on /account/delete without a query', () {
    expect(
      authRedirect(
        SessionStatus.signedOut,
        Uri.parse('/account/delete'),
        _allOn,
      ),
      '/login?redirect=%2Faccount%2Fdelete',
    );
  });

  test('signed in on /account/delete renders the page', () {
    expect(
      authRedirect(
        SessionStatus.signedIn,
        Uri.parse('/account/delete?client=volleyref'),
        _allOn,
      ),
      isNull,
    );
  });

  test('the login redirect value survives safeRedirectPath', () {
    expect(
      safeRedirectPath('/account/delete?client=volleyref'),
      '/account/delete?client=volleyref',
    );
  });

  test('a signed-out visitor of /?deleted=1 is not bounced', () {
    expect(
      authRedirect(
        SessionStatus.signedOut,
        Uri.parse('/?deleted=1&client=volleyref'),
        _allOn,
      ),
      isNull,
    );
  });

  test('a signed-in visitor of /?deleted=1 renders the landing page', () {
    expect(
      authRedirect(SessionStatus.signedIn, Uri.parse('/?deleted=1'), _allOn),
      isNull,
    );
  });

  test(
    'a signed-in visitor of / without deleted still goes to the dashboard',
    () {
      expect(
        authRedirect(SessionStatus.signedIn, Uri.parse('/'), _allOn),
        Routes.dashboard,
      );
    },
  );

  test('landingDeleted builds the landing location with the client', () {
    expect(Routes.landingDeleted(null), '/?deleted=1');
    expect(
      Routes.landingDeleted(ClientOrigin.volleyref),
      '/?deleted=1&client=volleyref',
    );
  });
}
