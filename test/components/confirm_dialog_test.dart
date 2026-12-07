import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/app_dependencies.dart';
import 'package:game_grid/components/confirm_dialog.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/domain/result.dart';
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

/// Pumps a page with a button that opens the dialog and records the result.
Future<void> _pumpOpener(
  WidgetTester tester, {
  required Future<Result<void>> Function() onConfirm,
  required List<bool> results,
  bool destructive = false,
}) {
  return pumpApp(
    tester,
    Builder(
      builder: (context) => Center(
        child: ElevatedButton(
          onPressed: () async {
            final ok = await showConfirmDialog(
              context,
              title: 'Delete league',
              message: 'Are you sure?',
              destructive: destructive,
              onConfirm: onConfirm,
            );
            results.add(ok);
          },
          child: const Text('open'),
        ),
      ),
    ),
    deps: _deps,
  );
}

// The confirm button shows a spinner (not its label) while pending, so find it by type.
FilledButton _confirmButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byType(FilledButton));

TextButton _cancelButton(WidgetTester tester) => tester.widget<TextButton>(
  find.widgetWithText(TextButton, _en.commonCancel),
);

void main() {
  testWidgets(
    'shows title, message and the cannot-undo line when destructive',
    (tester) async {
      await _pumpOpener(
        tester,
        onConfirm: () async => const Ok(null),
        results: [],
        destructive: true,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Delete league'), findsOneWidget);
      expect(find.text('Are you sure?'), findsOneWidget);
      expect(find.text(_en.commonCannotUndo), findsOneWidget);
    },
  );

  testWidgets('buttons are disabled while onConfirm is pending', (
    tester,
  ) async {
    final completer = Completer<Result<void>>();
    await _pumpOpener(tester, onConfirm: () => completer.future, results: []);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(_en.commonConfirm));
    await tester.pump();

    expect(_confirmButton(tester).onPressed, isNull);
    expect(_cancelButton(tester).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(const Ok(null));
    await tester.pumpAndSettle();
  });

  testWidgets('closes and returns true when onConfirm succeeds', (
    tester,
  ) async {
    final results = <bool>[];
    await _pumpOpener(
      tester,
      onConfirm: () async => const Ok(null),
      results: results,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(_en.commonConfirm));
    await tester.pumpAndSettle();

    expect(results, [true]);
    expect(find.text('Are you sure?'), findsNothing);
  });

  testWidgets('stays open and re-enables buttons when onConfirm fails', (
    tester,
  ) async {
    final results = <bool>[];
    await _pumpOpener(
      tester,
      onConfirm: () async => const Err(Network()),
      results: results,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(_en.commonConfirm));
    await tester.pumpAndSettle();

    expect(results, isEmpty);
    expect(find.text('Are you sure?'), findsOneWidget);
    expect(find.text(_en.errorNetwork), findsOneWidget);
    expect(_confirmButton(tester).onPressed, isNotNull);
    expect(_cancelButton(tester).onPressed, isNotNull);
  });

  testWidgets('Cancel closes and returns false without calling onConfirm', (
    tester,
  ) async {
    var calls = 0;
    final results = <bool>[];
    await _pumpOpener(
      tester,
      onConfirm: () async {
        calls++;
        return const Ok(null);
      },
      results: results,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(_en.commonCancel));
    await tester.pumpAndSettle();

    expect(calls, 0);
    expect(results, [false]);
  });

  testWidgets('barrier tap and system back do not close while pending', (
    tester,
  ) async {
    final completer = Completer<Result<void>>();
    final results = <bool>[];
    await _pumpOpener(
      tester,
      onConfirm: () => completer.future,
      results: results,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(_en.commonConfirm));
    await tester.pump();

    // Tap well outside the dialog (the modal barrier).
    await tester.tapAt(const Offset(5, 5));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Are you sure?'), findsOneWidget);

    // System back goes through the same route pop, which PopScope blocks.
    await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Are you sure?'), findsOneWidget);
    expect(results, isEmpty);

    completer.complete(const Ok(null));
    await tester.pump(const Duration(milliseconds: 300));
    expect(results, [true]);
  });

  testWidgets(
    'a thrown onConfirm re-enables the dialog and shows unknown error',
    (tester) async {
      final results = <bool>[];
      await _pumpOpener(
        tester,
        onConfirm: () async => throw StateError('boom'),
        results: results,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(_en.commonConfirm));
      await tester.pumpAndSettle();

      expect(results, isEmpty);
      expect(find.text('Are you sure?'), findsOneWidget);
      expect(find.text(_en.errorUnknown), findsOneWidget);
      expect(_confirmButton(tester).onPressed, isNotNull);
      expect(_cancelButton(tester).onPressed, isNotNull);
    },
  );
}
