import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/pages/not_found_page.dart';
import 'package:game_grid/pages/policy/policy_redirect_page.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// PolicyRedirectPage (S67 dev redirect). The web branch (full-page replace) runs only on the web
/// target and is not covered by this VM suite; off the web the page must show the 404 page and
/// never show a spinner (no redirect is pending).
void main() {
  for (final target in [
    '/policies/volleyref/index.html',
    '/policies/volleyref/pl/index.html',
    '/policies/gamegrid/index.html',
    '/policies/gamegrid/pl/index.html',
  ]) {
    testWidgets('$target: off the web it shows the 404 page', (tester) async {
      await pumpApp(
        tester,
        PolicyRedirectPage(target: target),
        deps: testAppDependencies(),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NotFoundPage), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  }
}
