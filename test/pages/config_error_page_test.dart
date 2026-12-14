import 'package:flutter/material.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:game_grid/pages/config_error_page.dart';

import '../helpers/test_dependencies.dart';

void main() {
  testWidgets('lists each problem define name', (tester) async {
    await tester.pumpWidget(
      Dependencies(
        dependencies: testAppDependencies(),
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ConfigErrorPage(problems: ['SITE_URL', 'ENV_NAME']),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('GameGrid-volley'), findsOneWidget);
    expect(find.text('SITE_URL'), findsOneWidget);
    expect(find.text('ENV_NAME'), findsOneWidget);
  });
}
