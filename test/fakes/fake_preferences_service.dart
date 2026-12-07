import 'package:game_grid/services/preferences_service.dart';

/// In-memory [PreferencesService] for tests. Keeps values in [values] so tests can inspect them.
class FakePreferencesService implements PreferencesService {
  FakePreferencesService([Map<String, String>? initial])
    : values = {...?initial};

  final Map<String, String> values;

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }
}
