import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/connectivity_controller.dart';
import 'package:game_grid/services/connectivity_probe.dart';

/// Probe whose answers are scripted: a bool per call, a hang, or an exception.
class FakeProbe implements ConnectivityProbe {
  final List<Object> script = [];
  int calls = 0;

  @override
  Future<bool> isOnline() async {
    calls++;
    if (script.isEmpty) return true;
    final next = script.removeAt(0);
    if (next is Completer<bool>) return next.future;
    if (next is Exception) throw next;
    return next as bool;
  }
}

void main() {
  group('ConnectivityController', () {
    test('starts online and does not probe until started', () {
      final probe = FakeProbe();
      final c = ConnectivityController(probe);
      expect(c.status, ConnectivityStatus.online);
      expect(c.isOffline, isFalse);
      expect(probe.calls, 0);
    });

    test(
      'a failed probe goes offline and a later success comes back',
      () async {
        final probe = FakeProbe()..script.addAll([false, true]);
        final c = ConnectivityController(probe);
        var notified = 0;
        c.addListener(() => notified++);

        await c.check();
        expect(c.status, ConnectivityStatus.offline);
        expect(c.isOffline, isTrue);
        expect(notified, 1);

        await c.check();
        expect(c.status, ConnectivityStatus.online);
        expect(notified, 2);
      },
    );

    test('an unchanged result does not notify', () async {
      final probe = FakeProbe()..script.addAll([true, true]);
      final c = ConnectivityController(probe);
      var notified = 0;
      c.addListener(() => notified++);
      await c.check();
      await c.check();
      expect(notified, 0);
    });

    test('a probe that hangs counts as offline after probeTimeout', () async {
      final probe = FakeProbe()..script.add(Completer<bool>());
      final c = ConnectivityController(
        probe,
        probeTimeout: const Duration(milliseconds: 20),
      );
      await c.check();
      expect(c.status, ConnectivityStatus.offline);
    });

    test('a probe that throws counts as offline', () async {
      final probe = FakeProbe()..script.add(Exception('boom'));
      final c = ConnectivityController(probe);
      await c.check();
      expect(c.status, ConnectivityStatus.offline);
    });

    test('reconnect listeners run once on offline to online only', () async {
      final probe = FakeProbe()..script.addAll([false, true, true, false]);
      final c = ConnectivityController(probe);
      var reconnects = 0;
      void onReconnect() => reconnects++;
      c.addReconnectListener(onReconnect);

      await c.check(); // offline
      expect(reconnects, 0);
      await c.check(); // back online
      expect(reconnects, 1);
      await c.check(); // still online
      expect(reconnects, 1);

      c.removeReconnectListener(onReconnect);
      await c.check(); // offline again
      await c.check(); // online, listener removed
      expect(reconnects, 1);
      c.dispose();
    });

    test(
      'start polls periodically and goes offline without a manual check',
      () async {
        final probe = FakeProbe()..script.addAll(List<bool>.filled(50, false));
        final c = ConnectivityController(
          probe,
          onlineInterval: const Duration(milliseconds: 5),
          offlineInterval: const Duration(milliseconds: 5),
          probeTimeout: const Duration(milliseconds: 50),
        );
        c.start();
        c.start(); // second start does nothing
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(c.isOffline, isTrue);
        expect(probe.calls, greaterThan(1));
        c.dispose();
      },
    );

    test('one failed periodic probe does not show the banner', () async {
      final probe = FakeProbe()..script.add(false);
      final c = ConnectivityController(
        probe,
        onlineInterval: const Duration(milliseconds: 1),
        offlineInterval: const Duration(milliseconds: 1),
      );
      c.start();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(probe.calls, greaterThan(1));
      expect(c.isOffline, isFalse);
      c.dispose();
    });

    test('pause stops the periodic probes and resume probes at once', () async {
      final probe = FakeProbe();
      final c = ConnectivityController(
        probe,
        onlineInterval: const Duration(milliseconds: 1),
        offlineInterval: const Duration(milliseconds: 1),
      );
      c.start();
      c.pause();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(probe.calls, 0);

      c.resume();
      expect(probe.calls, 1, reason: 'resume runs one probe synchronously');
      c.pause();
      final before = probe.calls;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(probe.calls, before);
      c.dispose();
    });

    test('a reported network failure probes at once', () async {
      final probe = FakeProbe()..script.add(false);
      final c = ConnectivityController(probe);
      c.onNetworkFailure();
      await Future<void>.delayed(Duration.zero);
      expect(probe.calls, 1);
      expect(c.isOffline, isTrue);
    });

    test('no second probe starts while one is unfinished', () async {
      final late = Completer<bool>();
      final probe = FakeProbe()..script.add(late);
      final c = ConnectivityController(
        probe,
        probeTimeout: const Duration(seconds: 5),
      );
      final first = c.check();
      final second = c.check();
      c.onNetworkFailure();
      expect(probe.calls, 1);
      late.complete(true);
      await Future.wait([first, second]);
      expect(c.isOffline, isFalse);
      expect(probe.calls, 1);
    });

    test('dispose stops polling and a late probe result is ignored', () async {
      final late = Completer<bool>();
      final probe = FakeProbe()..script.add(late);
      final c = ConnectivityController(
        probe,
        onlineInterval: const Duration(milliseconds: 1),
        offlineInterval: const Duration(milliseconds: 1),
        probeTimeout: const Duration(seconds: 5),
      );
      c.start();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      c.dispose();
      late.complete(false);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(probe.calls, 1);
    });
  });
}
