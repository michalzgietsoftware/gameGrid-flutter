import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';

import '../fakes/fake_supabase_helpers.dart';

class _TestController extends ChangeNotifier with LoadableController {}

void main() {
  group('LoadableController', () {
    test('starts idle with no error', () {
      final controller = _TestController();

      expect(controller.state, ViewState.idle);
      expect(controller.error, isNull);
    });

    test('loading -> ready on Ok and notifies at each step', () async {
      final controller = _TestController();
      final recorder = CallRecorder();
      final seen = <ViewState>[];
      controller.addListener(() => seen.add(controller.state));
      final gate = Completer<Result<void>>();

      final future = controller.run(() {
        recorder.record('load');
        return gate.future;
      });
      expect(controller.state, ViewState.loading);

      gate.complete(okVoid());
      await future;

      expect(controller.state, ViewState.ready);
      expect(controller.error, isNull);
      expect(seen, [ViewState.loading, ViewState.ready]);
      expect(recorder.countOf('load'), 1);
    });

    test('loading -> error on Err and exposes the AppError', () async {
      final controller = _TestController();

      await controller.run(() async => err<void>(const Forbidden()));

      expect(controller.state, ViewState.error);
      expect(controller.error, isA<Forbidden>());
    });

    test('a new run clears the previous error', () async {
      final controller = _TestController();
      await controller.run(() async => err<void>(const Network()));

      await controller.run(() async => okVoid());

      expect(controller.state, ViewState.ready);
      expect(controller.error, isNull);
    });

    test(
      'an older run finishing late does not overwrite a newer run',
      () async {
        final controller = _TestController();
        final slow = Completer<Result<void>>();
        final fast = Completer<Result<void>>();

        final slowRun = controller.run(() => slow.future);
        final fastRun = controller.run(() => fast.future);

        fast.complete(err<void>(const Forbidden()));
        await fastRun;
        expect(controller.state, ViewState.error);

        slow.complete(okVoid());
        await slowRun;

        expect(controller.state, ViewState.error);
        expect(controller.error, isA<Forbidden>());
      },
    );

    test(
      'a newer run finishing first wins over an older failing run',
      () async {
        final controller = _TestController();
        final slow = Completer<Result<void>>();
        final fast = Completer<Result<void>>();

        final slowRun = controller.run(() => slow.future);
        final fastRun = controller.run(() => fast.future);

        fast.complete(okVoid());
        await fastRun;
        slow.complete(err<void>(const Network()));
        await slowRun;

        expect(controller.state, ViewState.ready);
        expect(controller.error, isNull);
      },
    );

    test(
      'does not notify after dispose when the call completes late',
      () async {
        final controller = _TestController();
        final gate = Completer<Result<void>>();

        final future = controller.run(() => gate.future);
        controller.dispose();
        gate.complete(err<void>(const NotFound()));

        await expectLater(future, completes);
      },
    );

    test(
      'showLoading false keeps the state until the result arrives',
      () async {
        final controller = _TestController();
        await controller.run(() async => okVoid());
        final seen = <ViewState>[];
        controller.addListener(() => seen.add(controller.state));
        final gate = Completer<Result<void>>();

        final future = controller.run(() => gate.future, showLoading: false);
        expect(controller.state, ViewState.ready);
        expect(seen, isEmpty);

        gate.complete(err<void>(const Network()));
        await future;

        expect(controller.state, ViewState.error);
        expect(controller.error, isA<Network>());
        expect(seen, [ViewState.error]);
      },
    );

    test('notifyListeners after dispose is a no-op', () {
      final controller = _TestController()..dispose();

      expect(controller.notifyListeners, returnsNormally);
    });
  });
}
