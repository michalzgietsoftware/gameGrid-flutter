import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/admin_audit_entry.dart';
import 'package:game_grid/models/admin_user.dart';
import 'package:game_grid/pages/admin/admin_page.dart';

import '../../fakes/fake_account_role_service.dart';
import '../../fakes/fake_admin_service.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_dependencies.dart';

/// A user of the admin panel tests: `user<n>@example.com`, named when [name] is given.
AdminUser adminTestUser(
  int n, {
  String? name,
  Set<AccountRole> roles = const {},
  bool confirmed = true,
  DateTime? lastSignIn,
}) => AdminUser(
  userId: 'u$n',
  email: 'user${n.toString().padLeft(3, '0')}@example.com',
  fullName: name,
  emailConfirmed: confirmed,
  createdAt: DateTime.utc(2026, 12, 1, 12),
  lastSignInAt: lastSignIn,
  roles: roles,
);

/// An audit entry of the admin panel tests; [n] 1 is the newest.
AdminAuditEntry adminTestEntry(
  int n, {
  String action = 'role_granted',
  String role = 'referee',
}) => AdminAuditEntry(
  id: 'a$n',
  createdAt: DateTime.utc(2026, 12, 29, 12).subtract(Duration(minutes: n)),
  actorEmail: 'admin@example.com',
  action: action,
  targetEmail: 'user${n.toString().padLeft(3, '0')}@example.com',
  details: {'role': role},
);

/// Pumps the admin page for an account with [roles] on a [size] surface and settles it.
Future<void> pumpAdminPage(
  WidgetTester tester, {
  required FakeAdminService service,
  Set<AccountRole> roles = const {AccountRole.platformAdmin},
  Locale locale = const Locale('en'),
  Size size = const Size(1200, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpApp(
    tester,
    const AdminPage(),
    deps: testAppDependencies(
      admin: service,
      accountRoles: FakeAccountRoleService(roles: roles),
    ),
    locale: locale,
  );
  await tester.pumpAndSettle();
}
