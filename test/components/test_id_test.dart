import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/test_id.dart';

void main() {
  testWidgets(
    'TestId puts the identifier on its semantics node and keeps the child',
    (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TestId('add-team-button', child: Text('Add team')),
          ),
        ),
      );

      expect(find.text('Add team'), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(TestId)).identifier,
        'add-team-button',
      );
      handle.dispose();
    },
  );
}
