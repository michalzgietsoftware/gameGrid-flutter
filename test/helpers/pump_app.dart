import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';

/// Pumps [child] inside the same stack the app uses: [Dependencies], [MaterialApp] with the
/// l10n delegates and [AppTheme], in [locale] (English by default).
Future<void> pumpApp(
  WidgetTester tester,
  Widget child, {
  required AppDependencies deps,
  Locale locale = const Locale('en'),
}) {
  return tester.pumpWidget(
    Dependencies(
      dependencies: deps,
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
}
