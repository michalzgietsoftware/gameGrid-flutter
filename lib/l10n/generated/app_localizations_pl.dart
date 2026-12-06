// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Polish (`pl`).
class AppLocalizationsPl extends AppLocalizations {
  AppLocalizationsPl([String locale = 'pl']) : super(locale);

  @override
  String get appTitle => 'GameGrid';

  @override
  String get placeholderWelcome => 'Panel ligi dla amatorskiej siatkówki';

  @override
  String get placeholderNotConfigured =>
      'Supabase nie jest skonfigurowany. Przekaż SUPABASE_URL i SUPABASE_ANON_KEY przez --dart-define.';
}
