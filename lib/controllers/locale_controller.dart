import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';

import '../domain/result.dart';
import '../services/auth_service.dart';
import '../services/preferences_service.dart';
import '../services/profile_service.dart';

/// Holds the user's language override. `null` means follow the system locale.
///
/// The override is persisted under [prefKey] so it survives restarts. For a signed-in user the
/// language is also stored on the profile (S104), so the app emails match the chosen language.
class LocaleController extends ChangeNotifier {
  LocaleController(this._prefs, {this.profiles, this.auth});

  static const prefKey = 'pref_locale';

  final PreferencesService _prefs;

  /// Writes the language to the profile of a signed-in user; null in tests that do not need it.
  final ProfileService? profiles;

  /// Tells whether a session exists; null means no profile write.
  final AuthService? auth;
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
  ///
  /// With a session and a concrete locale the choice is also written to the profile. That write
  /// is best effort: a failure is logged and the local choice stands.
  Future<void> setLocale(Locale? locale) async {
    _locale = locale;
    if (locale == null) {
      await _prefs.remove(prefKey);
    } else {
      await _prefs.setString(prefKey, locale.languageCode);
    }
    notifyListeners();
    await _savePreferredLocale(locale);
  }

  Future<void> _savePreferredLocale(Locale? locale) async {
    final service = profiles;
    if (service == null || locale == null) return;
    if (auth?.currentUser == null) return;
    final result = await service.setPreferredLocale(locale.languageCode);
    if (result case Err(:final error)) {
      debugPrint('Preferred locale not saved: ${error.runtimeType}');
    }
  }
}
