import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';

import '../services/preferences_service.dart';

/// Holds the user's language override. `null` means follow the system locale.
///
/// The override is persisted under [prefKey] so it survives restarts.
class LocaleController extends ChangeNotifier {
  LocaleController(this._prefs);

  static const prefKey = 'pref_locale';

  final PreferencesService _prefs;
  Locale? _locale;

  /// The chosen locale, or `null` when the system locale is used.
  Locale? get locale => _locale;

  /// Reads the persisted override. Call once at startup.
  Future<void> load() async {
    final code = await _prefs.getString(prefKey);
    _locale = (code == null || code.isEmpty) ? null : Locale(code);
    notifyListeners();
  }

  /// Persists [locale] (or clears it for `null`) and notifies listeners.
  Future<void> setLocale(Locale? locale) async {
    _locale = locale;
    if (locale == null) {
      await _prefs.remove(prefKey);
    } else {
      await _prefs.setString(prefKey, locale.languageCode);
    }
    notifyListeners();
  }
}
