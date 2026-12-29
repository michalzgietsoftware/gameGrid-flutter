import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/account_roles_controller.dart';
import 'package:game_grid/controllers/referee_capability_controller.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/account_role.dart';

import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_auth_service.dart';
import '../fakes/fake_match_referee_service.dart';
import '../helpers/test_dependencies.dart';

/// Lets the unawaited account role read deliver its result.
Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  test(
    'nothing is held and nothing is loaded before the account roles are read',
    () {
      final roles = AccountRolesController(
        FakeAccountRoleService(roles: {AccountRole.referee}),
        SessionController(FakeAuthService()),
      );
      final c = RefereeCapabilityController(FakeMatchRefereeService(), roles);
      expect(c.loaded, isFalse);
      expect(c.held, isFalse);
    },
  );

  test('held follows the referee account role', () async {
    final accountRoles = FakeAccountRoleService(roles: {AccountRole.referee});
    final roles = signedInAccountRoles(accountRoles);
    final c = RefereeCapabilityController(FakeMatchRefereeService(), roles);
    await _flush();
    expect(c.loaded, isTrue);
    expect(c.held, isTrue);
  });

  test('withdraw calls the RPC, then reads the account roles again', () async {
    final accountRoles = FakeAccountRoleService(roles: {AccountRole.referee});
    final roles = signedInAccountRoles(accountRoles);
    final referees = FakeMatchRefereeService();
    final c = RefereeCapabilityController(referees, roles);
    await _flush();

    final result = await c.withdraw();

    expect(result, isA<Ok<void>>());
    expect(
      referees.recorder.calls.map((call) => call.method),
      contains('withdrawRefereeCapability'),
    );
    expect(accountRoles.recorder.countOf('myRoles'), 2);
    expect(c.error, isNull);
    expect(c.saving, isFalse);
  });

  test('a refused withdrawal keeps the status and sets error', () async {
    final accountRoles = FakeAccountRoleService(roles: {AccountRole.referee});
    final roles = signedInAccountRoles(accountRoles);
    final referees = FakeMatchRefereeService()..withdrawError = const Network();
    final c = RefereeCapabilityController(referees, roles);
    await _flush();

    final result = await c.withdraw();

    expect((result as Err<void>).error, const Network());
    expect(c.error, const Network());
    expect(c.held, isTrue);
    expect(accountRoles.recorder.countOf('myRoles'), 1);
    expect(c.saving, isFalse);
  });

  test('a second withdraw while one is in flight makes no call', () async {
    final roles = signedInAccountRoles(
      FakeAccountRoleService(roles: {AccountRole.referee}),
    );
    final referees = FakeMatchRefereeService();
    final c = RefereeCapabilityController(referees, roles);
    await _flush();

    final first = c.withdraw();
    final second = await c.withdraw();

    expect(
      second,
      const Err<void>(Conflict(ConflictKind.businessRuleViolation)),
    );
    await first;
    expect(referees.recorder.countOf('withdrawRefereeCapability'), 1);
  });
}
