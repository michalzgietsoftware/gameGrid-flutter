import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/components/offline_banner.dart';
import 'package:game_grid/controllers/connectivity_controller.dart';
import 'package:game_grid/services/connectivity_probe.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/pump_app.dart';
import '../helpers/test_dependencies.dart';

class _Probe implements ConnectivityProbe {
  bool online = true;

  @override
  Future<bool> isOnline() async => online;
}

/// Counts the probes it answers, so the lifecycle test can tell whether one ran.
class _CountingProbe implements ConnectivityProbe {
  int calls = 0;

  @override
  Future<bool> isOnline() async {
    calls++;
    return true;
  }
}

const _enText = 'You are offline. Showing the last loaded data.';
const _plText = 'Brak połączenia. Pokazujemy ostatnio wczytane dane.';

/// The banner above an empty body, as the app root mounts it.
Widget _host(ConnectivityController connectivity) => Column(
  children: [
    OfflineBanner(connectivity: connectivity),
    const Expanded(child: SizedBox()),
  ],
);

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('hidden while online, shown when offline, hidden when restored', (
    tester,
  ) async {
    final probe = _Probe();
    final connectivity = ConnectivityController(probe);
    await pumpApp(tester, _host(connectivity), deps: testAppDependencies());
    expect(find.text(_enText), findsNothing);

    probe.online = false;
    await tester.runAsync(connectivity.check);
    await tester.pump();
    expect(find.text(_enText), findsOneWidget);

    probe.online = true;
    await tester.runAsync(connectivity.check);
    await tester.pump();
    expect(find.text(_enText), findsNothing);
  });

  testWidgets('the offline text is a live region', (tester) async {
    final probe = _Probe()..online = false;
    final connectivity = ConnectivityController(probe);
    await pumpApp(tester, _host(connectivity), deps: testAppDependencies());
    await tester.runAsync(connectivity.check);
    await tester.pump();

    final live = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.liveRegion == true,
    );
    expect(live, findsOneWidget);
    expect(
      find.descendant(of: live, matching: find.text(_enText)),
      findsOneWidget,
    );
  });

  testWidgets('wraps at 320 dp with text scale 2 without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final probe = _Probe()..online = false;
    final connectivity = ConnectivityController(probe);
    await pumpApp(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: _host(connectivity),
        ),
      ),
      deps: testAppDependencies(),
    );
    await tester.runAsync(connectivity.check);
    await tester.pump();

    expect(find.text(_enText), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final locale in const [Locale('en'), Locale('pl')]) {
    testWidgets('shows its text in ${locale.languageCode}', (tester) async {
      final probe = _Probe()..online = false;
      final connectivity = ConnectivityController(probe);
      await pumpApp(
        tester,
        _host(connectivity),
        deps: testAppDependencies(),
        locale: locale,
      );
      await tester.runAsync(connectivity.check);
      await tester.pump();
      expect(
        find.text(locale.languageCode == 'pl' ? _plText : _enText),
        findsOneWidget,
      );
    });
  }

  group('ConnectivityFrame', () {
    testWidgets('removes the top padding once while offline', (tester) async {
      final probe = _Probe()..online = false;
      final connectivity = ConnectivityController(probe);
      await pumpApp(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(padding: const EdgeInsets.only(top: 40)),
            child: ConnectivityFrame(
              connectivity: connectivity,
              child: Builder(
                builder: (context) =>
                    Text('top ${MediaQuery.paddingOf(context).top}'),
              ),
            ),
          ),
        ),
        deps: testAppDependencies(),
      );
      // Online: the content keeps the status bar inset.
      expect(find.text('top 40.0'), findsOneWidget);

      await tester.runAsync(connectivity.check);
      await tester.pump();
      expect(find.text(_enText), findsOneWidget);
      // Offline: the banner already padded the status bar, the content does not pad it again.
      expect(find.text('top 0.0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pauses with the app and probes once on resume', (
      tester,
    ) async {
      final probe = _CountingProbe();
      final connectivity = ConnectivityController(probe);
      await pumpApp(
        tester,
        ConnectivityFrame(connectivity: connectivity, child: const SizedBox()),
        deps: testAppDependencies(),
      );
      connectivity.start();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(probe.calls, 0);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(probe.calls, 1);

      // Dispose the controller so its pending 20 s timer does not outlive the test.
      connectivity.dispose();
    });

    testWidgets(
      'runs onResumed when the app returns to the foreground (S138)',
      (tester) async {
        final connectivity = ConnectivityController(_CountingProbe());
        var resumed = 0;
        await pumpApp(
          tester,
          ConnectivityFrame(
            connectivity: connectivity,
            onResumed: () => resumed++,
            child: const SizedBox(),
          ),
          deps: testAppDependencies(),
        );

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        expect(resumed, 0);

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        expect(resumed, 1);

        connectivity.dispose();
      },
    );
  });
}
