import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/design/tokens.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/l10n/generated/app_localizations_en.dart';
import 'package:game_grid/l10n/generated/app_localizations_pl.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/pages/admin/admin_user_details.dart';
import 'package:game_grid/pages/admin/admin_users_tab.dart';

import '../../fakes/fake_admin_service.dart';
import '../../helpers/bundled_fonts.dart';
import 'admin_test_support.dart';

final _en = AppLocalizationsEn();
final _pl = AppLocalizationsPl();

const _narrow = Size(400, 900);

FakeAdminService _service() => FakeAdminService(
  users: [
    adminTestUser(
      1,
      name: 'Ann Lee',
      roles: {AccountRole.organizer, AccountRole.referee},
      lastSignIn: DateTime.utc(2026, 12, 20, 8),
    ),
    adminTestUser(2, name: 'Bob Stone', confirmed: false),
    adminTestUser(3, roles: {AccountRole.platformAdmin}),
  ],
);

/// The switch of the role named [label] in the details.
Finder _switch(String label) => find.widgetWithText(SwitchListTile, label);

/// The close button of the details (the snackbar has a close icon too).
Finder get _close => find.descendant(
  of: find.byType(AdminUserDetails),
  matching: find.byIcon(Icons.close),
);

bool _isOn(WidgetTester tester, String label) =>
    tester.widget<SwitchListTile>(_switch(label)).value;

Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  // before the debounce nothing is searched
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledRoboto);

  testWidgets('lists the accounts with names and role chips', (tester) async {
    await pumpAdminPage(tester, service: _service());

    expect(find.text('user001@example.com'), findsOneWidget);
    expect(find.text('Ann Lee'), findsOneWidget);
    expect(find.text('Bob Stone'), findsOneWidget);
    expect(find.widgetWithText(Chip, _en.adminRoleOrganizer), findsOneWidget);
    expect(find.widgetWithText(Chip, _en.adminRoleReferee), findsOneWidget);
    expect(find.widgetWithText(Chip, _en.adminRoleAdmin), findsOneWidget);
    expect(find.text(_en.adminSearchHint), findsOneWidget);
  });

  testWidgets('the list sits on a card and each row has a chevron', (
    tester,
  ) async {
    await pumpAdminPage(tester, service: _service());

    expect(find.byType(Card), findsWidgets);
    expect(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.byIcon(Icons.chevron_right),
      ),
      findsNWidgets(3),
    );
  });

  testWidgets('the list card ends after its last row (S167)', (tester) async {
    await pumpAdminPage(tester, service: _service());

    final card = tester.getRect(
      find.descendant(
        of: find.byType(AdminUsersTab),
        matching: find.byType(Card),
      ),
    );
    final lastRow = tester.getRect(find.byType(ListTile).last);
    expect(card.bottom, closeTo(lastRow.bottom, 1));
    expect(card.height, lessThan(500));
  });

  testWidgets(
    'the selected row is surfaceVariant with a gold start bar (S167)',
    (tester) async {
      await pumpAdminPage(tester, service: _service());
      final bar = find.byKey(const ValueKey('admin-selected-u1'));
      expect(bar, findsNothing);

      await tester.tap(find.text('user001@example.com'));
      await tester.pumpAndSettle();

      expect(bar, findsOneWidget);
      final decoration =
          tester.widget<DecoratedBox>(bar).decoration as BoxDecoration;
      final border = decoration.border! as BorderDirectional;
      expect(border.start.color, AppColors.gold);
      expect(border.start.width, 3);
      final tile = tester.widget<ListTile>(
        find.descendant(of: bar, matching: find.byType(ListTile)),
      );
      final ctx = tester.element(find.byType(AdminUsersTab));
      expect(tile.selectedTileColor, AppColors.surfaceVariant(ctx));
      expect(tile.selectedColor, AppColors.textPrimary(ctx));
      expect(tile.hoverColor, AppColors.surfaceVariant(ctx));
      // other rows get no bar
      expect(find.byKey(const ValueKey('admin-selected-u2')), findsNothing);
    },
  );

  testWidgets('searches after the debounce and shows the matches', (
    tester,
  ) async {
    final service = _service();
    await pumpAdminPage(tester, service: service);
    final before = service.recorder.countOf('searchUsers');

    await tester.enterText(find.byType(TextField), 'bob');
    await tester.pump(const Duration(milliseconds: 100));
    expect(service.recorder.countOf('searchUsers'), before);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();

    expect(service.recorder.countOf('searchUsers'), before + 1);
    expect(service.recorder.calls.last.args, ['bob', 50, 0]);
    expect(find.text('user002@example.com'), findsOneWidget);
    expect(find.text('user001@example.com'), findsNothing);
  });

  testWidgets('a search without a match says so', (tester) async {
    await pumpAdminPage(tester, service: _service());

    await _search(tester, 'nobody');

    expect(find.text(_en.adminNoUsers), findsOneWidget);
  });

  testWidgets('Load more appends the next page of accounts', (tester) async {
    final service = FakeAdminService(
      users: [for (var n = 1; n <= 55; n++) adminTestUser(n)],
    );
    await pumpAdminPage(tester, service: service);

    await tester.dragUntilVisible(
      find.text(_en.adminLoadMore),
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    await tester.tap(find.text(_en.adminLoadMore));
    await tester.pumpAndSettle();

    expect(service.recorder.calls.last.args, ['', 50, 50]);
    await tester.dragUntilVisible(
      find.text('user055@example.com'),
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    expect(find.text('user055@example.com'), findsOneWidget);
    expect(find.text(_en.adminLoadMore), findsNothing);
  });

  testWidgets('a failed search shows the error with Retry', (tester) async {
    final service = _service()..searchError = const Network();
    await pumpAdminPage(tester, service: service);

    expect(find.text(_en.commonRetry), findsOneWidget);
    service.searchError = null;
    await tester.tap(find.text(_en.commonRetry));
    await tester.pumpAndSettle();

    expect(find.text('user001@example.com'), findsOneWidget);
  });

  group('details on a wide screen', () {
    testWidgets('show the account and the role switches', (tester) async {
      await pumpAdminPage(tester, service: _service());

      await tester.tap(find.text('user001@example.com'));
      await tester.pumpAndSettle();

      expect(find.text(_en.adminEmailConfirmed), findsOneWidget);
      expect(find.textContaining('Registered'), findsOneWidget);
      expect(find.textContaining('Last sign-in'), findsOneWidget);
      expect(find.text(_en.adminRoles), findsOneWidget);
      expect(_isOn(tester, _en.adminRoleOrganizer), isTrue);
      expect(_isOn(tester, _en.adminRoleTeamOwner), isFalse);
      expect(_isOn(tester, _en.adminRoleReferee), isTrue);
    });

    testWidgets('an unconfirmed account that never signed in says so', (
      tester,
    ) async {
      await pumpAdminPage(tester, service: _service());

      await tester.tap(find.text('user002@example.com'));
      await tester.pumpAndSettle();

      expect(find.text(_en.adminEmailNotConfirmed), findsOneWidget);
      expect(find.text(_en.adminLastSignInNever), findsOneWidget);
    });

    testWidgets('an admin account shows the Administrator line, not a switch', (
      tester,
    ) async {
      await pumpAdminPage(tester, service: _service());

      await tester.tap(find.text('user003@example.com'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(AdminUserDetails),
          matching: find.text(_en.adminRoleAdmin),
        ),
        findsOneWidget,
      );
      expect(find.byType(SwitchListTile), findsNWidgets(3));
    });

    testWidgets('a switch grants the role through the service', (tester) async {
      final service = _service();
      await pumpAdminPage(tester, service: service);
      await tester.tap(find.text('user001@example.com'));
      await tester.pumpAndSettle();

      await tester.tap(_switch(_en.adminRoleTeamOwner));
      await tester.pumpAndSettle();

      expect(service.recorder.calls.last.method, 'setUserRole');
      expect(service.recorder.calls.last.args, [
        'u1',
        AccountRole.teamOwner,
        true,
      ]);
      expect(_isOn(tester, _en.adminRoleTeamOwner), isTrue);
      expect(find.text(_en.adminRoleGranted), findsOneWidget);
      // the row shows the new role chip as well
      expect(find.widgetWithText(Chip, _en.adminRoleTeamOwner), findsOneWidget);
    });

    testWidgets('a switch revokes a role without asking', (tester) async {
      final service = _service();
      await pumpAdminPage(tester, service: service);
      await tester.tap(find.text('user001@example.com'));
      await tester.pumpAndSettle();

      await tester.tap(_switch(_en.adminRoleOrganizer));
      await tester.pumpAndSettle();

      expect(service.recorder.calls.last.args, [
        'u1',
        AccountRole.organizer,
        false,
      ]);
      expect(_isOn(tester, _en.adminRoleOrganizer), isFalse);
      expect(find.text(_en.adminRoleRevoked), findsOneWidget);
    });

    testWidgets('revoking referee asks first, and Cancel changes nothing', (
      tester,
    ) async {
      final service = _service();
      await pumpAdminPage(tester, service: service);
      await tester.tap(find.text('user001@example.com'));
      await tester.pumpAndSettle();

      await tester.tap(_switch(_en.adminRoleReferee));
      await tester.pumpAndSettle();

      expect(find.text(_en.adminRevokeRefereeConfirm), findsOneWidget);
      expect(service.recorder.countOf('setUserRole'), 0);
      await tester.tap(find.text(_en.commonCancel));
      await tester.pumpAndSettle();

      expect(service.recorder.countOf('setUserRole'), 0);
      expect(_isOn(tester, _en.adminRoleReferee), isTrue);
    });

    testWidgets('confirming the referee revoke calls the service', (
      tester,
    ) async {
      final service = _service();
      await pumpAdminPage(tester, service: service);
      await tester.tap(find.text('user001@example.com'));
      await tester.pumpAndSettle();

      await tester.tap(_switch(_en.adminRoleReferee));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_en.commonConfirm));
      await tester.pumpAndSettle();

      expect(service.recorder.calls.last.args, [
        'u1',
        AccountRole.referee,
        false,
      ]);
      expect(_isOn(tester, _en.adminRoleReferee), isFalse);
      expect(find.text(_en.adminRoleRevoked), findsOneWidget);
    });

    testWidgets('a refusal keeps the switch and shows the message', (
      tester,
    ) async {
      final service = _service()..roleError = const Forbidden();
      await pumpAdminPage(tester, service: service);
      await tester.tap(find.text('user001@example.com'));
      await tester.pumpAndSettle();

      await tester.tap(_switch(_en.adminRoleTeamOwner));
      await tester.pumpAndSettle();

      expect(_isOn(tester, _en.adminRoleTeamOwner), isFalse);
      expect(find.text(_en.errorForbidden), findsOneWidget);
      expect(find.text(_en.adminRoleGranted), findsNothing);
    });

    testWidgets('a refused referee revoke keeps the dialog and the switch', (
      tester,
    ) async {
      final service = _service()..roleError = const Forbidden();
      await pumpAdminPage(tester, service: service);
      await tester.tap(find.text('user001@example.com'));
      await tester.pumpAndSettle();

      await tester.tap(_switch(_en.adminRoleReferee));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_en.commonConfirm));
      await tester.pumpAndSettle();

      expect(find.text(_en.errorForbidden), findsOneWidget);
      await tester.tap(find.text(_en.commonCancel));
      await tester.pumpAndSettle();
      expect(_isOn(tester, _en.adminRoleReferee), isTrue);
    });

    testWidgets('the close button closes the panel', (tester) async {
      await pumpAdminPage(tester, service: _service());
      await tester.tap(find.text('user001@example.com'));
      await tester.pumpAndSettle();

      await tester.tap(_close);
      await tester.pumpAndSettle();

      expect(find.text(_en.adminRoles), findsNothing);
    });
  });

  group('details on a narrow screen', () {
    testWidgets('open in a sheet and switch a role', (tester) async {
      final service = _service();
      await pumpAdminPage(tester, service: service, size: _narrow);

      await tester.tap(find.text('user001@example.com'));
      await tester.pumpAndSettle();

      expect(find.text(_en.adminRoles), findsOneWidget);
      await tester.tap(_switch(_en.adminRoleTeamOwner));
      await tester.pumpAndSettle();
      expect(service.recorder.calls.last.args, [
        'u1',
        AccountRole.teamOwner,
        true,
      ]);
      expect(_isOn(tester, _en.adminRoleTeamOwner), isTrue);

      await tester.tap(_close);
      await tester.pumpAndSettle();
      expect(find.text(_en.adminRoles), findsNothing);
    });
  });

  testWidgets('the Polish texts show', (tester) async {
    await pumpAdminPage(
      tester,
      service: _service(),
      locale: const Locale('pl'),
    );

    expect(find.text(_pl.adminSearchHint), findsOneWidget);
    await tester.tap(find.text('user001@example.com'));
    await tester.pumpAndSettle();
    expect(find.text(_pl.adminRoles), findsOneWidget);
    expect(find.text(_pl.adminRoleTeamOwner), findsOneWidget);
  });
}
