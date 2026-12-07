import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../pages/home_page.dart';
import '../pages/not_found_page.dart';
import '../pages/placeholder_page.dart';
import 'routes.dart';

/// Same shape as go_router's redirect callback. The auth guard (S11) supplies one.
typedef RedirectFn = FutureOr<String?> Function(
  BuildContext context,
  GoRouterState state,
);

/// Builds the app router with the full legacy route table.
///
/// Every route currently shows a [PlaceholderPage]; feature specs replace the
/// builder of their own route. [refresh] re-runs [redirect] when it notifies
/// (the auth session in S11). Unknown paths show [NotFoundPage].
GoRouter createRouter({Listenable? refresh, RedirectFn? redirect}) {
  return GoRouter(
    refreshListenable: refresh,
    redirect: redirect,
    errorBuilder: (context, state) => const NotFoundPage(),
    routes: [
      // Only reachable when the configuration is valid: the app shows
      // ConfigErrorPage for every route otherwise (see GameGridApp).
      GoRoute(
        path: Routes.landing,
        builder: (context, state) => const HomePage(supabaseConfigured: true),
      ),
      _placeholder(Routes.login),
      _placeholder(Routes.register),
      _placeholder(Routes.resetPassword),
      _placeholder(Routes.updatePassword),
      _placeholder(Routes.profile),
      _placeholder(Routes.dashboard),
      GoRoute(
        path: Routes.league,
        builder: (context, state) => PlaceholderPage(
          routeName: Routes.league,
          note: LeagueTab.fromQuery(
            state.uri.queryParameters[Routes.leagueTabQuery],
          ).name,
        ),
      ),
      _placeholder(Routes.match),
      _placeholder(Routes.policyVolleyref),
      _placeholder(Routes.policyVolleyrefPl),
    ],
  );
}

GoRoute _placeholder(String path) => GoRoute(
  path: path,
  builder: (context, state) => PlaceholderPage(routeName: path),
);
