import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'design/app_theme.dart';
import 'l10n/generated/app_localizations.dart';
import 'pages/config_error_page.dart';
import 'pages/home_page.dart';
import 'services/app_config.dart';
import 'services/supabase_provider.dart';

/// Root widget: theme, localization and routing.
class GameGridApp extends StatelessWidget {
  GameGridApp({super.key, required this.config, this.supabase})
    : _router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) {
              final problems = config.validate();
              if (problems.isNotEmpty) {
                return ConfigErrorPage(problems: problems);
              }
              return HomePage(supabaseConfigured: config.isSupabaseConfigured);
            },
          ),
        ],
      );

  final AppConfig config;

  /// Null while the configuration is invalid (Supabase is then not initialised).
  final SupabaseProvider? supabase;
  final GoRouter _router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: _router,
    );
  }
}
