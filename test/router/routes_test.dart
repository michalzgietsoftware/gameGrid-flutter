import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/router/routes.dart';

void main() {
  group('Routes.backPathFor', () {
    test('league page and its tabs go back to the dashboard', () {
      expect(Routes.backPathFor('/leagues/l1'), Routes.dashboard);
      expect(
        Routes.backPathFor(Routes.leagueTabPath('l1', LeagueTab.schedule)),
        Routes.dashboard,
      );
      expect(Routes.backPathFor(Routes.leaguePath('a b/c')), Routes.dashboard);
    });

    test('an encoded league id still counts as one segment', () {
      expect(Routes.backPathFor('/leagues/a%2Fb'), Routes.dashboard);
    });

    test('pages without a parent route have none', () {
      for (final location in [
        Routes.landing,
        Routes.dashboard,
        Routes.login,
        Routes.register,
        Routes.resetPassword,
        Routes.updatePassword,
        Routes.authCallback,
        Routes.profile,
        Routes.policyVolleyref,
        Routes.policyVolleyrefPl,
        Routes.devGallery,
        Routes.splash,
        '/matches/m1',
        '/public/leagues/l1',
        '/leagues',
        '/leagues/l1/extra',
        '/unknown',
      ]) {
        expect(Routes.backPathFor(location), isNull, reason: location);
      }
    });
  });
}
