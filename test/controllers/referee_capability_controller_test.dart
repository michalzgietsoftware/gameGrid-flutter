import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/controllers/referee_capability_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';

import '../fakes/fake_match_referee_service.dart';

void main() {
  test('load reads the server state', () async {
    final service = FakeMatchRefereeService(capability: true);
    final c = RefereeCapabilityController(service);
    expect(c.enabled, isFalse);
    await c.load();
    expect(c.state, ViewState.ready);
    expect(c.enabled, isTrue);
  });

  test('a load error is the controller error for the retry', () async {
    final service = FakeMatchRefereeService()
      ..capabilityError = const Network();
    final c = RefereeCapabilityController(service);
    await c.load();
    expect(c.state, ViewState.error);
    expect(c.error, const Network());
  });

  test('setEnabled calls the RPC and then shows the server state', () async {
    final service = FakeMatchRefereeService();
    final c = RefereeCapabilityController(service);
    await c.load();
    final result = await c.setEnabled(true);
    expect(result, isA<Ok<void>>());
    expect(
      service.recorder.calls.map((call) => call.method),
      contains('setRefereeCapability'),
    );
    expect(c.enabled, isTrue);
    expect(c.saveError, isNull);
    expect(c.saving, isFalse);
  });

  test('a refused change keeps the server state and sets saveError', () async {
    final service = FakeMatchRefereeService()
      ..setCapabilityError = const Forbidden();
    final c = RefereeCapabilityController(service);
    await c.load();
    final result = await c.setEnabled(true);
    expect((result as Err<void>).error, const Forbidden());
    expect(c.enabled, isFalse);
    expect(c.saveError, const Forbidden());
  });
}
