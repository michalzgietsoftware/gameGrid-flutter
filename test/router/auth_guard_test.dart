import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/router/auth_guard.dart';

const _allOn = FeatureFlags.allOn();
const _registerOff = FeatureFlags(
  registerAccount: false,
  deleteLeague: true,
  lifecycle: true,
  detailPages: true,
);

/// Expected value for a signed-out visit to a protected path (the redirect is URL-encoded).
const _loginDashboard = '/login?redirect=%2Fdashboard';
const _splashDashboard = '/splash?redirect=%2Fdashboard';

void main() {
  // (status, path, flags, recoveryPending) -> expected redirect (null: no redirect).
  final cases = <(SessionStatus, String, FeatureFlags, bool, String?)>[
    // Unknown: splash for everything except the always-open paths.
    (SessionStatus.unknown, '/', _allOn, false, '/splash?redirect=%2F'),
    (
      SessionStatus.unknown,
      '/login',
      _allOn,
      false,
      '/splash?redirect=%2Flogin',
    ),
    (SessionStatus.unknown, '/dashboard', _allOn, false, _splashDashboard),
    (
      SessionStatus.unknown,
      '/leagues/abc?tab=teams',
      _allOn,
      false,
      '/splash?redirect=%2Fleagues%2Fabc%3Ftab%3Dteams',
    ),
    (
      SessionStatus.unknown,
      '/profile',
      _allOn,
      true,
      '/splash?redirect=%2Fprofile',
    ),
    (SessionStatus.unknown, '/splash', _allOn, false, null),
    (SessionStatus.unknown, '/matches/abc', _allOn, false, null),
    (SessionStatus.unknown, '/public/leagues/l1', _allOn, false, null),
    (SessionStatus.unknown, '/policies/volleyref', _allOn, false, null),
    (SessionStatus.unknown, '/dev/gallery', _allOn, false, null),
    (SessionStatus.unknown, '/auth/callback', _allOn, false, null),
    (
      SessionStatus.unknown,
      '/auth/callback?type=recovery',
      _allOn,
      false,
      null,
    ),

    // Signed out.
    (SessionStatus.signedOut, '/', _allOn, false, null),
    (SessionStatus.signedOut, '/login', _allOn, false, null),
    (SessionStatus.signedOut, '/register', _allOn, false, null),
    (SessionStatus.signedOut, '/reset-password', _allOn, false, null),
    (SessionStatus.signedOut, '/update-password', _allOn, false, null),
    (SessionStatus.signedOut, '/matches/9f1c', _allOn, false, null),
    (SessionStatus.signedOut, '/public/leagues/9f1c', _allOn, false, null),
    (SessionStatus.signedOut, '/policies/volleyref/pl', _allOn, false, null),
    (SessionStatus.signedOut, '/dev/gallery', _allOn, false, null),
    (SessionStatus.signedOut, '/auth/callback', _allOn, false, null),
    (SessionStatus.signedOut, '/staff/claim', _allOn, false, null),
    (SessionStatus.signedIn, '/staff/claim', _allOn, false, null),
    (SessionStatus.unknown, '/staff/claim', _allOn, false, null),
    (
      SessionStatus.signedOut,
      '/auth/callback?type=recovery',
      _allOn,
      true,
      null,
    ),
    (SessionStatus.signedOut, '/dashboard', _allOn, false, _loginDashboard),
    (
      SessionStatus.signedOut,
      '/leagues/abc?tab=teams',
      _allOn,
      false,
      '/login?redirect=%2Fleagues%2Fabc%3Ftab%3Dteams',
    ),
    (
      SessionStatus.signedOut,
      '/profile',
      _allOn,
      false,
      '/login?redirect=%2Fprofile',
    ),
    (SessionStatus.signedOut, '/register', _registerOff, false, '/'),
    (SessionStatus.signedOut, '/reset-password', _registerOff, false, null),
    (SessionStatus.signedOut, '/splash', _allOn, false, '/'),
    (
      SessionStatus.signedOut,
      '/splash?redirect=%2Fdashboard',
      _allOn,
      false,
      _loginDashboard,
    ),
    (SessionStatus.signedOut, '/unknown-path', _allOn, false, null),

    // Signed in.
    (SessionStatus.signedIn, '/', _allOn, false, '/dashboard'),
    (SessionStatus.signedIn, '/login', _allOn, false, '/dashboard'),
    (SessionStatus.signedIn, '/register', _allOn, false, '/dashboard'),
    (SessionStatus.signedIn, '/register', _registerOff, false, '/dashboard'),
    (SessionStatus.signedIn, '/reset-password', _allOn, false, null),
    (SessionStatus.signedIn, '/update-password', _allOn, false, null),
    (SessionStatus.signedIn, '/matches/9f1c', _allOn, false, null),
    (SessionStatus.signedIn, '/public/leagues/9f1c', _allOn, false, null),
    (SessionStatus.signedIn, '/policies/volleyref', _allOn, false, null),
    (SessionStatus.signedIn, '/dev/gallery', _allOn, false, null),
    (SessionStatus.signedIn, '/auth/callback', _allOn, false, null),
    (SessionStatus.signedIn, '/auth/callback?type=signup', _allOn, false, null),
    (SessionStatus.signedIn, '/dashboard', _allOn, false, null),
    (SessionStatus.signedIn, '/leagues/abc', _allOn, false, null),
    (SessionStatus.signedIn, '/profile', _allOn, false, null),
    (SessionStatus.signedIn, '/splash', _allOn, false, '/dashboard'),
    (
      SessionStatus.signedIn,
      '/splash?redirect=%2Fleagues%2Fabc%3Ftab%3Dteams',
      _allOn,
      false,
      '/leagues/abc?tab=teams',
    ),
    (
      SessionStatus.signedIn,
      '/splash?redirect=%2F%2Fevil.com',
      _allOn,
      false,
      '/dashboard',
    ),

    // Invitations (S62): protected like the league pages; the signed-out visitor returns to the link.
    (
      SessionStatus.signedOut,
      '/invitations/abc123',
      _allOn,
      false,
      '/login?redirect=%2Finvitations%2Fabc123',
    ),
    (
      SessionStatus.signedOut,
      '/invitations',
      _allOn,
      false,
      '/login?redirect=%2Finvitations',
    ),
    (SessionStatus.signedIn, '/invitations/abc123', _allOn, false, null),
    (SessionStatus.signedIn, '/invitations', _allOn, false, null),
    // A signed-in visitor on the auth pages goes back to the carried invitation link (S62).
    (
      SessionStatus.signedIn,
      '/login?redirect=%2Finvitations%2Fabc123',
      _allOn,
      false,
      '/invitations/abc123',
    ),
    (
      SessionStatus.signedIn,
      '/register?redirect=%2Finvitations%2Fabc123',
      _allOn,
      false,
      '/invitations/abc123',
    ),
    // The carried value must be an in-app path that is not an auth page; otherwise the dashboard.
    (
      SessionStatus.signedIn,
      '/login?redirect=%2Flogin',
      _allOn,
      false,
      '/dashboard',
    ),
    (
      SessionStatus.signedIn,
      '/register?redirect=%2Fregister',
      _allOn,
      false,
      '/dashboard',
    ),
    (
      SessionStatus.signedIn,
      '/login?redirect=%2F%2Fevil.com',
      _allOn,
      false,
      '/dashboard',
    ),

    // Recovery: the callback page hands over to update-password; `/` and the auth pages are the fallback.
    (SessionStatus.signedIn, '/update-password', _allOn, true, null),
    (SessionStatus.signedIn, '/', _allOn, true, '/update-password'),
    (SessionStatus.signedIn, '/login', _allOn, true, '/update-password'),
    (SessionStatus.signedIn, '/dashboard', _allOn, true, null),
    (SessionStatus.signedIn, '/splash', _allOn, true, '/update-password'),

    // My teams (S97): protected like the dashboard, the redirect keeps the requested path.
    (
      SessionStatus.signedOut,
      '/teams',
      _allOn,
      false,
      '/login?redirect=%2Fteams',
    ),
    (
      SessionStatus.signedOut,
      '/teams/p1/manage',
      _allOn,
      false,
      '/login?redirect=%2Fteams%2Fp1%2Fmanage',
    ),
    (SessionStatus.signedIn, '/teams', _allOn, false, null),
    (SessionStatus.signedIn, '/teams/p1/manage', _allOn, false, null),

    // My refereeing (S106): protected like My teams.
    (
      SessionStatus.signedOut,
      '/referee-assignments',
      _allOn,
      false,
      '/login?redirect=%2Freferee-assignments',
    ),
    (SessionStatus.signedIn, '/referee-assignments', _allOn, false, null),
    // Admin panel (S143): signed in only; the page itself shows not-found without platform_admin.
    (
      SessionStatus.signedOut,
      '/admin',
      _allOn,
      false,
      '/login?redirect=%2Fadmin',
    ),
    (SessionStatus.signedIn, '/admin', _allOn, false, null),
    // Statistics access (S112): protected like the team editor (the statisticians need it too).
    (
      SessionStatus.signedOut,
      '/teams/p1/statistics',
      _allOn,
      false,
      '/login?redirect=%2Fteams%2Fp1%2Fstatistics',
    ),
    (SessionStatus.signedIn, '/teams/p1/statistics', _allOn, false, null),
    (
      SessionStatus.unknown,
      '/teams/p1/manage',
      _allOn,
      false,
      '/splash?redirect=%2Fteams%2Fp1%2Fmanage',
    ),
  ];

  for (final (status, path, flags, recovery, expected) in cases) {
    test('$status $path (registerAccount: ${flags.registerAccount}, '
        'recovery: $recovery) -> ${expected ?? 'no redirect'}', () {
      final result = authRedirect(
        status,
        Uri.parse(path),
        flags,
        recoveryPending: recovery,
      );
      expect(result, expected);
    });
  }
}
