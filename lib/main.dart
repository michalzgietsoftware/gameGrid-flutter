import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app.dart';
import 'app_bootstrap.dart';
import 'app_dependencies.dart';
import 'services/app_config.dart';
import 'services/preferences_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
      ),
    ),
  );
}
