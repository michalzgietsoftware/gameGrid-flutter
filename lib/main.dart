import 'package:flutter/material.dart';

import 'app.dart';
import 'services/app_config.dart';
import 'services/supabase_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  // Invalid or missing defines skip Supabase; the app then shows ConfigErrorPage.
  final supabase = config.validate().isEmpty
      ? await SupabaseProvider.initialize(config)
      : null;
  runApp(GameGridApp(config: config, supabase: supabase));
}
