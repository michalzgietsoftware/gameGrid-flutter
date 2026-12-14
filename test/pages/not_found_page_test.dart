import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/app_scaffold.dart';
import 'package:game_grid/pages/not_found_page.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_dependencies.dart';

/// Every semantics node in the tree below [node] that has the header flag.
Iterable<SemanticsData> _headers(SemanticsNode node) sync* {
  final data = node.getSemanticsData();
  if (data.flagsCollection.isHeader) yield data;
  final children = <SemanticsNode>[];
  node.visitChildren((child) {
    children.add(child);
    return true;
  });
  for (final child in children) {
    yield* _headers(child);
  }
}

void main() {
  testWidgets(
    'not-found identifier reaches its own node; the heading is one header (S113)',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester, const NotFoundPage(), deps: testAppDependencies());
      await tester.pumpAndSettle();

      // The e2e tests find the node by identifier (flt-semantics-identifier on the web).
      expect(find.bySemanticsIdentifier('not-found'), findsOneWidget);
      final body = tester.getSemantics(find.bySemanticsIdentifier('not-found'));
      expect(body.label, 'The page you are looking for does not exist.');
      expect(body.label, isNot(contains('Page not found')));

      // The heading text is visible once and is the only header on the page.
      expect(find.text('Page not found'), findsOneWidget);
      final headers = _headers(tester.getSemantics(find.byType(AppScaffold)))
          .where((data) => data.label == 'Page not found')
          .toList();
      expect(headers, hasLength(1));
      handle.dispose();
    },
  );
}
