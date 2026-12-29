import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';

import '../../fakes/fake_admin_service.dart';
import '../../helpers/bundled_fonts.dart';
import 'admin_test_support.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

Future<void> _openActivity(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(Tab, _en.adminTabActivity));
  await tester.pumpAndSettle();
}

String _granted(int n) => _en.adminActionRoleGranted(
  'admin@example.com',
  _en.adminRoleReferee,
  'user${n.toString().padLeft(3, '0')}@example.com',
);

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('lists the log in the order the server sends it, newest first', (
    tester,
  ) async {
    final service = FakeAdminService(
      entries: [
        adminTestEntry(1),
        adminTestEntry(2, action: 'role_revoked', role: 'team_owner'),
      ],
    );
    await pumpAdminPage(tester, service: service);
    await _openActivity(tester);

    expect(find.text(_granted(1)), findsOneWidget);
    final revoked = _en.adminActionRoleRevoked(
      'admin@example.com',
      _en.adminRoleTeamOwner,
      'user002@example.com',
    );
    expect(find.text(revoked), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(_granted(1))).dy,
      lessThan(tester.getTopLeft(find.text(revoked)).dy),
    );
    expect(find.text(_en.adminLoadMore), findsNothing);
  });

  testWidgets('the lines are in Polish', (tester) async {
    final service = FakeAdminService(entries: [adminTestEntry(1)]);
    await pumpAdminPage(tester, service: service, locale: const Locale('pl'));
    await tester.tap(find.widgetWithText(Tab, _pl.adminTabActivity));
    await tester.pumpAndSettle();

    expect(
      find.text(
        _pl.adminActionRoleGranted(
          'admin@example.com',
          _pl.adminRoleReferee,
          'user001@example.com',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Load more appends the next page', (tester) async {
    final service = FakeAdminService(
      entries: [for (var n = 1; n <= 55; n++) adminTestEntry(n)],
    );
    await pumpAdminPage(tester, service: service);
    await _openActivity(tester);

    await tester.dragUntilVisible(
      find.text(_en.adminLoadMore),
      find.byType(ListView).last,
      const Offset(0, -300),
    );
    expect(find.text(_granted(51)), findsNothing);
    await tester.tap(find.text(_en.adminLoadMore));
    await tester.pumpAndSettle();

    expect(service.recorder.calls.last.method, 'auditEntries');
    expect(service.recorder.calls.last.args, [50, 50]);
    await tester.dragUntilVisible(
      find.text(_granted(55)),
      find.byType(ListView).last,
      const Offset(0, -300),
    );
    expect(find.text(_granted(55)), findsOneWidget);
    expect(find.text(_en.adminLoadMore), findsNothing);
  });

  testWidgets('an empty log says so', (tester) async {
    await pumpAdminPage(tester, service: FakeAdminService());
    await _openActivity(tester);

    expect(find.text(_en.adminNoActivity), findsOneWidget);
  });

  testWidgets('a failed read shows the error with Retry', (tester) async {
    final service = FakeAdminService(entries: [adminTestEntry(1)])
      ..auditError = const Network();
    await pumpAdminPage(tester, service: service);
    await _openActivity(tester);

    expect(find.text(_en.commonRetry), findsOneWidget);
    service.auditError = null;
    await tester.tap(find.text(_en.commonRetry));
    await tester.pumpAndSettle();

    expect(find.text(_granted(1)), findsOneWidget);
  });

  testWidgets('shows the S144 account actions with their texts', (
    tester,
  ) async {
    final service = FakeAdminService(
      entries: [
        adminTestEntry(1, action: 'password_reset_sent'),
        adminTestEntry(2, action: 'email_changed'),
        adminTestEntry(3, action: 'full_name_changed'),
      ],
    );
    await pumpAdminPage(tester, service: service);
    await _openActivity(tester);

    expect(
      find.text(
        _en.adminActionPasswordResetSent(
          'admin@example.com',
          'user001@example.com',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        _en.adminActionEmailChanged('admin@example.com', 'user002@example.com'),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        _en.adminActionFullNameChanged(
          'admin@example.com',
          'user003@example.com',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the S144 lines are in Polish', (tester) async {
    final service = FakeAdminService(
      entries: [adminTestEntry(1, action: 'password_reset_sent')],
    );
    await pumpAdminPage(tester, service: service, locale: const Locale('pl'));
    await tester.tap(find.widgetWithText(Tab, _pl.adminTabActivity));
    await tester.pumpAndSettle();

    expect(
      find.text(
        _pl.adminActionPasswordResetSent(
          'admin@example.com',
          'user001@example.com',
        ),
      ),
      findsOneWidget,
    );
  });
}
