import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app.dart';
import 'app_bootstrap.dart';
import 'app_dependencies.dart';
import 'services/app_config.dart';
import 'services/preferences_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // E2E builds (--dart-define=E2E=true, S48) enable the semantics tree at once, so the browser tests
  // find the widgets by their semantics identifiers without activating the web placeholder first.
  if (const bool.fromEnvironment('E2E')) {
    SemanticsBinding.instance.ensureSemantics();
  }
  // Web URLs without `#`; hosts must rewrite every path to index.html (netlify.toml).
  usePathUrlStrategy();
  final boot = await bootstrapApp(
    config: AppConfig.fromEnvironment(),
    preferences: SharedPreferencesService(),
  );
  runApp(
    Dependencies(
      dependencies: boot.dependencies,
      child: GameGridApp(
        config: boot.config,
        supabase: boot.supabase,
        localeController: boot.localeController,
        enableDevGallery: boot.enableDevGallery,
        session: boot.dependencies.session,
        flags: boot.dependencies.flags,
        connectivity: boot.dependencies.connectivity,
        // Account roles are read again on resume (S138).
        onResumed: () => boot.dependencies.accountRoles.refresh(),
      ),
    ),
  );
}
