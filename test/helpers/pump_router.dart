import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/design/app_theme.dart';
import 'package:game_grid/l10n/generated/app_localizations.dart';
import 'package:go_router/go_router.dart';

/// Mounts [routes] in a go_router that starts at [location], inside the same stack as the app
/// ([Dependencies], l10n, [AppTheme]). Use it for pages that navigate: tests read the router's
/// location instead of a screen.
Future<GoRouter> pumpTestRouter(
  WidgetTester tester, {
  required AppDependencies deps,
  required String location,
  required List<RouteBase> routes,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
}) async {
  final router = GoRouter(initialLocation: location, routes: routes);
  await tester.pumpWidget(
    Dependencies(
      dependencies: deps,
      child: MaterialApp.router(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  return router;
}

/// The full location of [router], path, query and fragment.
String currentLocation(GoRouter router) =>
    router.routeInformationProvider.value.uri.toString();

/// A route that shows [label] as its only text. Used as the destination in navigation tests.
GoRoute labelledRoute(String path, String label) => GoRoute(
  path: path,
  builder: (context, state) => Scaffold(body: Text(label)),
);
