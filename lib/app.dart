import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'controllers/locale_controller.dart';
import 'design/app_theme.dart';
import 'l10n/generated/app_localizations.dart';
import 'pages/config_error_page.dart';
import 'pages/home_page.dart';
import 'services/app_config.dart';
import 'services/supabase_provider.dart';

/// Root widget: theme, localization and routing.
class GameGridApp extends StatelessWidget {
  GameGridApp({
    super.key,
    required this.config,
    this.supabase,
    this.localeController,
  }) : _locale = localeController ?? ValueNotifier<Locale?>(null),
       _router = GoRouter(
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

  /// Null means the system locale is always used.
  final LocaleController? localeController;

  /// Listened to for locale changes; a no-op notifier when [localeController] is null.
  final Listenable _locale;
  final GoRouter _router;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _locale,
      builder: (context, _) => MaterialApp.router(
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        locale: localeController?.locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: _router,
      ),
    );
  }
}
