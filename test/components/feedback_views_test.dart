import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/empty_view.dart';
import 'package:game_grid/components/loading_view.dart';
import 'package:game_grid/components/snackbar_service.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/services/preferences_service.dart';
import 'package:game_grid/domain/build_info.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_dependencies.dart';

class _NoopPreferences implements PreferencesService {
  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<void> setString(String key, String value) async {}

  @override
  Future<void> remove(String key) async {}
}

final _deps = fakeDependencies(
  preferences: _NoopPreferences(),
  flags: const FeatureFlags.allOn(),
  buildInfo: const BuildInfo(version: 'v0.1.2', envName: 'local'),
);

final _en = AppLocalizationsEn();

/// A Scaffold with a button that runs [onTap]; snackbars need a Scaffold ancestor.
Widget _snackbarHost(void Function(BuildContext context) onTap) {
  return Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: ElevatedButton(
          onPressed: () => onTap(context),
          child: const Text('go'),
        ),
      ),
    ),
  );
}

void main() {
  group('LoadingView', () {
    testWidgets('spinner is labelled with commonLoading', (tester) async {
      await pumpApp(tester, const LoadingView(), deps: _deps);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.bySemanticsLabel(_en.commonLoading), findsOneWidget);
    });

    testWidgets('skeleton renders rowCount placeholder rows', (tester) async {
      await pumpApp(
        tester,
        const LoadingView(skeleton: true, rowCount: 4),
        deps: _deps,
      );

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.bySemanticsLabel(_en.commonLoading), findsOneWidget);
      // The skeleton Column holds rowCount Containers; the test harness adds none of its own.
      final rows = find.descendant(
        of: find.byType(Column),
        matching: find.byType(Container),
      );
      expect(rows, findsNWidgets(4));
    });
  });

  group('EmptyView', () {
    testWidgets('shows title and body, no action without a label', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const EmptyView(
          icon: Icons.inbox,
          title: 'No teams',
          body: 'Add the first team to start.',
        ),
        deps: _deps,
      );

      expect(find.text('No teams'), findsOneWidget);
      expect(find.text('Add the first team to start.'), findsOneWidget);
      expect(find.text('Add team'), findsNothing);
    });

    testWidgets('action without callback is shown disabled', (tester) async {
      await pumpApp(
        tester,
        const EmptyView(
          icon: Icons.inbox,
          title: 'No teams',
          body: 'Add the first team to start.',
          actionLabel: 'Add team',
        ),
        deps: _deps,
      );

      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
      expect(find.text('Add team'), findsOneWidget);
    });

    testWidgets('action button calls onAction', (tester) async {
      var taps = 0;
      await pumpApp(
        tester,
        EmptyView(
          icon: Icons.inbox,
          title: 'No teams',
          body: 'Add the first team to start.',
          actionLabel: 'Add team',
          onAction: () => taps++,
        ),
        deps: _deps,
      );

      await tester.tap(find.text('Add team'));
      await tester.pump();

      expect(taps, 1);
    });
  });

  group('SnackbarService', () {
    const service = SnackbarService();

    testWidgets('showSuccess shows the message and auto-dismisses after 4 s', (
      tester,
    ) async {
      await pumpApp(
        tester,
        _snackbarHost((context) => service.showSuccess(context, 'Saved')),
        deps: _deps,
      );

      await tester.tap(find.text('go'));
      await tester.pump();
      expect(find.text('Saved'), findsOneWidget);

      // Still visible well inside the 4 s window (enter animation included).
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Saved'), findsOneWidget);

      // Gone once the display duration and the exit animation have elapsed.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsNothing);
    });

    testWidgets('showError uses the theme error colour', (tester) async {
      await pumpApp(
        tester,
        _snackbarHost((context) => service.showError(context, 'Failed')),
        deps: _deps,
      );

      await tester.tap(find.text('go'));
      await tester.pump();

      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      final scheme = Theme.of(tester.element(find.byType(Scaffold)))
          .colorScheme;
      expect(snackBar.backgroundColor, scheme.error);
      expect(snackBar.duration, SnackbarService.displayDuration);
      await tester.pumpAndSettle(SnackbarService.displayDuration);
    });
  });
}
