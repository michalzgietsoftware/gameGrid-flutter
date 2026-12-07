import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/locale_controller.dart';

import '../fakes/fake_preferences_service.dart';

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
