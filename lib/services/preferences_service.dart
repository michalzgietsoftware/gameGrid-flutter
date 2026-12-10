import 'package:shared_preferences/shared_preferences.dart';

/// Key-value preferences on the device. Controllers depend on this interface so tests can pass a fake.
abstract class PreferencesService {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
  Future<void> remove(String key);
}

/// [PreferencesService] backed by `shared_preferences` (the only code importing it).
class SharedPreferencesService implements PreferencesService {
  @override
  Future<String?> getString(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  @override
  Future<void> setString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  @override
  Future<void> remove(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}
