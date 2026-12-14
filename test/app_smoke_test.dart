import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/controllers/locale_controller.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/pages/config_error_page.dart';
import 'package:game_grid/pages/league/league_detail_page.dart';
import 'package:game_grid/pages/placeholder_page.dart';
import 'package:game_grid/services/app_config.dart';

import 'fakes/fake_auth_service.dart';
import 'fakes/fake_preferences_service.dart';
import 'helpers/test_dependencies.dart';

const _validConfig = AppConfig(
  supabaseUrl: 'http://127.0.0.1:54321',
  supabaseAnonKey: 'k',
  siteUrl: 'http://localhost:8080',
  envName: 'local',
);

const _invalidConfig = AppConfig(
  supabaseUrl: '',
  supabaseAnonKey: '',
  siteUrl: '',
  envName: '',
);

const _taglineEn = 'The easiest way to manage your volleyball league.';
const _taglinePl = 'Najprostszy sposób na prowadzenie ligi siatkówki.';

/// The app mounted the way `main.dart` mounts it: [Dependencies] above [GameGridApp].
///
/// A valid config starts the session as `bootstrapApp` does: signed in when [signedIn], otherwise
/// signed out. An invalid config never starts it (Supabase is not initialised).
Widget _app(
  AppConfig config, {
  LocaleController? localeController,
  bool signedIn = false,
}) {
  final deps = testAppDependencies();
  if (config.validate().isEmpty) {
    final auth = deps.auth as FakeAuthService;
    if (signedIn) {
      auth.currentUser = const AppUser(
        id: 'user-1',
        email: 'player@example.com',
      );
      deps.session.start();
    } else {
      deps.session.start();
      auth.emit(AuthEvent.signedOut);
    }
  }
  return Dependencies(
    dependencies: deps,
    child: GameGridApp(
      config: config,
      localeController: localeController,
      session: deps.session,
      flags: deps.flags,
    ),
  );
}

/// Starts the app on [route] (go_router reads the initial location from the platform).
void _startAt(WidgetTester tester, String route) {
  tester.binding.platformDispatcher.defaultRouteNameTestValue = route;
  addTearDown(
    () => tester.binding.platformDispatcher.defaultRouteNameTestValue = '/',
  );
}

void main() {
  testWidgets('boots and shows the landing page', (tester) async {
    await tester.pumpWidget(_app(_validConfig));
    await tester.pumpAndSettle();

    expect(find.text('GameGrid-volley'), findsOneWidget);
    expect(find.text(_taglineEn), findsOneWidget);
  });

  testWidgets('invalid config shows ConfigErrorPage instead of crashing', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_invalidConfig));
    await tester.pumpAndSettle();

    expect(find.byType(ConfigErrorPage), findsOneWidget);
    expect(find.text('SUPABASE_URL'), findsOneWidget);
  });

  testWidgets('invalid config replaces a deep route too', (tester) async {
    _startAt(tester, '/leagues/abc?tab=schedule');
    await tester.pumpWidget(_app(_invalidConfig));
    await tester.pumpAndSettle();

    expect(find.byType(ConfigErrorPage), findsOneWidget);
    expect(find.byType(PlaceholderPage), findsNothing);
    expect(find.text('SUPABASE_URL'), findsOneWidget);
  });

  testWidgets('valid config shows the league page on a deep route', (
    tester,
  ) async {
    _startAt(tester, '/leagues/abc?tab=schedule');
    await tester.pumpWidget(_app(_validConfig, signedIn: true));
    await tester.pumpAndSettle();

    expect(find.byType(ConfigErrorPage), findsNothing);
    // No league in the fake service: the league page shows its not-found state (S21).
    expect(find.byType(LeagueDetailPage), findsOneWidget);
    expect(find.byType(PlaceholderPage), findsNothing);
    expect(find.text('League not found.'), findsOneWidget);
  });

  testWidgets('changing the LocaleController locale re-renders the app', (
    tester,
  ) async {
    final locale = LocaleController(FakePreferencesService());
    await tester.pumpWidget(_app(_validConfig, localeController: locale));
    await tester.pumpAndSettle();
    expect(find.text(_taglineEn), findsOneWidget);

    await tester.runAsync(() => locale.setLocale(const Locale('pl')));
    await tester.pumpAndSettle();
    expect(find.text(_taglinePl), findsOneWidget);
    expect(find.text(_taglineEn), findsNothing);

    await tester.runAsync(() => locale.setLocale(const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text(_taglineEn), findsOneWidget);
    expect(find.text(_taglinePl), findsNothing);
  });

  testWidgets('a stored locale is applied at start', (tester) async {
    final locale = LocaleController(
      FakePreferencesService({LocaleController.prefKey: 'pl'}),
    );
    await tester.runAsync(locale.load);
    await tester.pumpWidget(_app(_validConfig, localeController: locale));
    await tester.pumpAndSettle();

    expect(find.text(_taglinePl), findsOneWidget);
  });
}
