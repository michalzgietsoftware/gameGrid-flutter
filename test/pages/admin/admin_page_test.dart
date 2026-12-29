import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/pages/not_found_page.dart';

import '../../fakes/fake_admin_service.dart';
import '../../helpers/bundled_fonts.dart';
import 'admin_test_support.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('an admin sees the heading and the two tabs', (tester) async {
    await pumpAdminPage(tester, service: FakeAdminService());

    expect(find.text(_en.adminPanel), findsWidgets);
    expect(find.widgetWithText(Tab, _en.adminTabUsers), findsOneWidget);
    expect(find.widgetWithText(Tab, _en.adminTabActivity), findsOneWidget);
    expect(find.byType(NotFoundPage), findsNothing);
  });

  testWidgets('the tabs are in Polish', (tester) async {
    await pumpAdminPage(
      tester,
      service: FakeAdminService(),
      locale: const Locale('pl'),
    );

    expect(find.widgetWithText(Tab, _pl.adminTabUsers), findsOneWidget);
    expect(find.widgetWithText(Tab, _pl.adminTabActivity), findsOneWidget);
  });

  testWidgets('without platform_admin the page is the not-found view', (
    tester,
  ) async {
    final service = FakeAdminService();
    await pumpAdminPage(
      tester,
      service: service,
      roles: {AccountRole.organizer, AccountRole.referee},
    );

    expect(find.byType(NotFoundPage), findsOneWidget);
    expect(find.text(_en.adminTabUsers), findsNothing);
    // no admin call is made for an account without the role
    expect(service.recorder.calls, isEmpty);
  });

  testWidgets('an account without any role gets the not-found view', (
    tester,
  ) async {
    await pumpAdminPage(tester, service: FakeAdminService(), roles: const {});

    expect(find.byType(NotFoundPage), findsOneWidget);
  });

  testWidgets('the tabs switch between Users and Activity', (tester) async {
    final service = FakeAdminService(
      users: [adminTestUser(1)],
      entries: [adminTestEntry(1)],
    );
    await pumpAdminPage(tester, service: service);

    expect(find.text('user001@example.com'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, _en.adminTabActivity));
    await tester.pumpAndSettle();

    expect(
      find.text(
        _en.adminActionRoleGranted(
          'admin@example.com',
          _en.adminRoleReferee,
          'user001@example.com',
        ),
      ),
      findsOneWidget,
    );
  });
}
