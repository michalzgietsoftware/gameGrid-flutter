import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'components/offline_banner.dart';
import 'controllers/connectivity_controller.dart';
import 'controllers/locale_controller.dart';
import 'controllers/session_controller.dart';
import 'design/app_theme.dart';
import 'domain/feature_flags.dart';
import 'l10n/generated/app_localizations.dart';
import 'pages/config_error_page.dart';
import 'router/app_router.dart';
import 'router/auth_guard.dart';
import 'services/app_config.dart';
import 'services/supabase_provider.dart';

/// Root widget: theme, localization and routing.
class GameGridApp extends StatelessWidget {
  GameGridApp({
    super.key,
    required this.config,
    this.supabase,
    this.localeController,
    this.enableDevGallery = false,
    required this.session,
    required this.flags,
    this.connectivity,
    this.onResumed,
  }) : _locale = localeController ?? ValueNotifier<Locale?>(null),
       _router = createRouter(
         refresh: session,
         redirect: (context, state) => authRedirect(
           session.status,
           state.uri,
           flags,
           recoveryPending: session.recoveryPending,
         ),
         enableDevGallery: enableDevGallery,
         localeController: localeController,
       );

  final AppConfig config;

  /// Null while the configuration is invalid (Supabase is then not initialised).
  final SupabaseProvider? supabase;

  /// Null means the system locale is always used.
  final LocaleController? localeController;

  /// Registers `/dev/gallery`; only true for the `local` environment (see `isDevGalleryEnabled`).
  final bool enableDevGallery;

  /// Drives the auth redirect (S11); the router re-evaluates it on every session change.
  final SessionController session;

  /// Feature flags read by the auth guard (`/register` needs `registerAccount`).
  final FeatureFlags flags;

  /// Drives the offline banner above the app (S52). Null hides it.
  final ConnectivityController? connectivity;

  /// Runs when the app returns to the foreground (S138); only used with [connectivity].
  final VoidCallback? onResumed;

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
        // Invalid configuration replaces every route, not only `/`.
        builder: (context, child) {
          final problems = config.validate();
          if (problems.isNotEmpty) {
            return ConfigErrorPage(problems: problems);
          }
          final connectivity = this.connectivity;
          if (connectivity == null) return child!;
          return ConnectivityFrame(
            connectivity: connectivity,
            onResumed: onResumed,
            child: child!,
          );
        },
      ),
    );
  }
}
