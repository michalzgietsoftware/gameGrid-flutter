import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/locale_controller.dart';
import 'package:game_grid/services/preferences_service.dart';

/// In-memory [PreferencesService] for controller tests.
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

void main() {
  group('LocaleController', () {
    test('locale is null (system) before any setLocale', () {
      final controller = LocaleController(FakePreferencesService());

      expect(controller.locale, isNull);
    });

    test('load keeps null when nothing is persisted', () async {
      final prefs = FakePreferencesService();
      final controller = LocaleController(prefs);

      await controller.load();

      expect(controller.locale, isNull);
    });

    test('setLocale updates state, persists the code and notifies', () async {
      final prefs = FakePreferencesService();
      final controller = LocaleController(prefs);
      var notifications = 0;
      controller.addListener(() => notifications++);

      await controller.setLocale(const Locale('pl'));

      expect(controller.locale, const Locale('pl'));
      expect(prefs.values[LocaleController.prefKey], 'pl');
      expect(notifications, 1);
    });

    test('a persisted locale is restored by load', () async {
      final prefs = FakePreferencesService({LocaleController.prefKey: 'pl'});
      final controller = LocaleController(prefs);

      await controller.load();

      expect(controller.locale, const Locale('pl'));
    });

    test(
      'setLocale(null) clears the persisted value and follows system',
      () async {
        final prefs = FakePreferencesService({LocaleController.prefKey: 'pl'});
        final controller = LocaleController(prefs);
        await controller.load();

        await controller.setLocale(null);

        expect(controller.locale, isNull);
        expect(prefs.values.containsKey(LocaleController.prefKey), isFalse);
      },
    );

    test('a new controller restores what the previous one persisted', () async {
      final prefs = FakePreferencesService();
      await LocaleController(prefs).setLocale(const Locale('en'));

      final restored = LocaleController(prefs);
      await restored.load();

      expect(restored.locale, const Locale('en'));
    });
  });
}
