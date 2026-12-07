// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'GameGrid';

  @override
  String get placeholderWelcome => 'League admin for amateur volleyball';

  @override
  String get placeholderNotConfigured =>
      'Supabase is not configured. Pass SUPABASE_URL and SUPABASE_ANON_KEY with --dart-define.';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonSaving => 'Saving...';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonLoading => 'Loading...';

  @override
  String commonRequired(String field) {
    return '$field is required';
  }

  @override
  String get commonLanguage => 'Language';
}
