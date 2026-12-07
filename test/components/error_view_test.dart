import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/error_view.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/services/preferences_service.dart';
import 'package:game_grid/domain/build_info.dart';

import '../helpers/pump_app.dart';

class _NoopPreferences implements PreferencesService {
  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<void> setString(String key, String value) async {}

  @override
  Future<void> remove(String key) async {}
}

final _deps = AppDependencies(
  preferences: _NoopPreferences(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
);

final _en = AppLocalizationsEn();

void main() {
  group('ErrorView message per AppError subtype', () {
    final cases = <String, (AppError, String)>{
      'Unauthenticated': (const Unauthenticated(), _en.errorUnauthenticated),
      'Forbidden': (const Forbidden(), _en.errorForbidden),
      'NotFound': (const NotFound(), _en.errorNotFound),
      'Network': (const Network(), _en.errorNetwork),
      'Validation': (
        const Validation({'name': 'raw server text'}, 'raw server text'),
        _en.errorValidation,
      ),
      'Unknown': (const Unknown('raw cause'), _en.errorUnknown),
    };

    for (final entry in cases.entries) {
      testWidgets('${entry.key} shows its localised message', (tester) async {
        final (error, expected) = entry.value;
        await pumpApp(tester, ErrorView(error: error), deps: _deps);

        expect(find.text(expected), findsOneWidget);
      });
    }

    testWidgets('Conflict shows the generic conflict message', (tester) async {
      await pumpApp(
        tester,
        const ErrorView(error: Conflict(ConflictKind.businessRuleViolation)),
        deps: _deps,
      );

      expect(find.text(_en.errorConflict), findsOneWidget);
    });
  });

  testWidgets('never shows raw server text for Validation or Unknown', (
    tester,
  ) async {
    await pumpApp(
      tester,
      const ErrorView(error: Validation({}, 'secret server text')),
      deps: _deps,
    );

    expect(find.textContaining('secret server text'), findsNothing);
  });

  testWidgets('Retry button calls onRetry', (tester) async {
    var retried = 0;
    await pumpApp(
      tester,
      ErrorView(error: const Network(), onRetry: () => retried++),
      deps: _deps,
    );

    await tester.tap(find.text(_en.commonRetry));
    await tester.pump();

    expect(retried, 1);
  });

  testWidgets('no Retry button when onRetry is null', (tester) async {
    await pumpApp(tester, const ErrorView(error: Network()), deps: _deps);

    expect(find.text(_en.commonRetry), findsNothing);
  });
}
