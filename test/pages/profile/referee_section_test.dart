import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/account_roles_controller.dart';
import 'package:game_grid/controllers/referee_capability_controller.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/build_info.dart';
import 'package:game_grid/domain/feature_flags.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/pages/profile/referee_section.dart';

import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_auth_service.dart';
import '../../fakes/fake_match_referee_service.dart';
import '../../fakes/fake_preferences_service.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

final _en = AppLocalizationsEn();

/// Mounts the section with a controller over [accountRoles]; [signedIn] false leaves the roles unread.
Future<FakeMatchRefereeService> _pump(
  WidgetTester tester, {
  required FakeAccountRoleService accountRoles,
  FakeMatchRefereeService? referees,
  bool signedIn = true,
}) async {
  final service = referees ?? FakeMatchRefereeService();
  final roles = signedIn
      ? signedInAccountRoles(accountRoles)
      : AccountRolesController(
          accountRoles,
          SessionController(FakeAuthService()),
        );
  final controller = RefereeCapabilityController(service, roles);
  addTearDown(controller.dispose);
  await pumpApp(
    tester,
    Scaffold(body: RefereeSection(controller: controller)),
    deps: fakeDependencies(
      preferences: FakePreferencesService(),
      flags: const FeatureFlags.allOn(),
      buildInfo: const BuildInfo(version: 'v0.9.1', envName: 'local'),
    ),
  );
  await tester.pumpAndSettle();
  return service;
}

Finder _withdrawButton() =>
    find.widgetWithText(OutlinedButton, _en.profileRefereeWithdraw);

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('shows nothing until the account roles are read', (tester) async {
    await _pump(
      tester,
      accountRoles: FakeAccountRoleService(roles: {AccountRole.referee}),
      signedIn: false,
    );
    expect(find.text(_en.profileRefereeHeld), findsNothing);
    expect(find.text(_en.profileRefereeNotHeld), findsNothing);
  });

  testWidgets('a held role shows the status and the withdraw action', (
    tester,
  ) async {
    await _pump(
      tester,
      accountRoles: FakeAccountRoleService(roles: {AccountRole.referee}),
    );
    expect(find.text(_en.profileRefereeHeld), findsOneWidget);
    expect(_withdrawButton(), findsOneWidget);
    // Read-only: no switch any more.
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets(
    'a role not held says the administrator grants it, with no action',
    (tester) async {
      await _pump(tester, accountRoles: FakeAccountRoleService());
      expect(find.text(_en.profileRefereeNotHeld), findsOneWidget);
      expect(_withdrawButton(), findsNothing);
      expect(find.byType(Switch), findsNothing);
    },
  );

  testWidgets('cancelling the confirmation makes no call', (tester) async {
    final referees = await _pump(
      tester,
      accountRoles: FakeAccountRoleService(roles: {AccountRole.referee}),
    );
    await tester.tap(_withdrawButton());
    await tester.pumpAndSettle();
    expect(find.text(_en.profileRefereeWithdrawConfirm), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, _en.commonCancel));
    await tester.pumpAndSettle();
    expect(referees.recorder.countOf('withdrawRefereeCapability'), 0);
  });

  testWidgets('confirming withdraws the role and shows the new status', (
    tester,
  ) async {
    final accountRoles = FakeAccountRoleService(roles: {AccountRole.referee});
    final referees = await _pump(tester, accountRoles: accountRoles);
    // The database removes the role when the call succeeds; the reread shows it.
    accountRoles.roles = {};

    await tester.tap(_withdrawButton());
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pumpAndSettle();

    expect(referees.recorder.countOf('withdrawRefereeCapability'), 1);
    expect(find.text(_en.profileRefereeNotHeld), findsOneWidget);
    expect(_withdrawButton(), findsNothing);
  });

  testWidgets('a refused withdrawal shows the error under the status', (
    tester,
  ) async {
    final referees = FakeMatchRefereeService()..withdrawError = const Network();
    await _pump(
      tester,
      accountRoles: FakeAccountRoleService(roles: {AccountRole.referee}),
      referees: referees,
    );
    await tester.tap(_withdrawButton());
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(_en.profileRefereeHeld), findsOneWidget);
    expect(find.text(_en.errorNetwork), findsWidgets);
  });
}
