import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/admin_users_controller.dart';
import 'package:game_grid/controllers/base_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/admin_user.dart';
import 'package:game_grid/services/admin_service.dart';

import '../fakes/fake_admin_service.dart';
import '../helpers/app_error_matchers.dart';

AdminUser _user(int n, {String? name, Set<AccountRole> roles = const {}}) =>
    AdminUser(
      userId: 'u$n',
      email: 'user${n.toString().padLeft(3, '0')}@example.com',
      fullName: name,
      emailConfirmed: true,
      createdAt: DateTime.utc(2026, 12, 1),
      lastSignInAt: null,
      roles: roles,
    );

const _debounce = Duration(milliseconds: 20);

Future<void> _afterDebounce() => Future<void>.delayed(_debounce * 4);

void main() {
  late FakeAdminService service;
  late AdminUsersController controller;

  AdminUsersController build({int pageSize = 3}) =>
      AdminUsersController(service, debounce: _debounce, pageSize: pageSize);

  setUp(() {
    service = FakeAdminService(
      users: [
        _user(1, name: 'Ann Lee', roles: {AccountRole.organizer}),
        _user(2, name: 'Bob Stone'),
        _user(3),
        _user(4, name: 'Cleo Ann'),
        _user(5),
      ],
    );
    controller = build();
  });

  tearDown(() => controller.dispose());

  test('load reads the first page and shows hasMore for a full page', () async {
    await controller.load();

    expect(controller.state, ViewState.ready);
    expect(controller.users.map((u) => u.userId), ['u1', 'u2', 'u3']);
    expect(controller.hasMore, isTrue);
    expect(service.recorder.calls.single.args, ['', 3, 0]);
  });

  test('a short page has no more', () async {
    service.users = service.users.take(2).toList();

    await controller.load();

    expect(controller.hasMore, isFalse);
  });

  test('loadMore appends the next page and ends on a short page', () async {
    await controller.load();

    await controller.loadMore();

    expect(controller.users.map((u) => u.userId), [
      'u1',
      'u2',
      'u3',
      'u4',
      'u5',
    ]);
    expect(controller.hasMore, isFalse);
    expect(service.recorder.calls.last.args, ['', 3, 3]);

    await controller.loadMore();
    expect(service.recorder.countOf('searchUsers'), 2);
  });

  test('loadMore sends the query of the search its page belongs to', () async {
    controller.setQuery('example');
    await _afterDebounce();
    expect(service.recorder.calls.last.args, ['example', 3, 0]);

    // The text changes, but the new search has not run yet: the next page is still a page of 'example'.
    controller.setQuery('ann');
    await controller.loadMore();

    expect(service.recorder.calls.last.args, ['example', 3, 3]);
    expect(controller.users.map((u) => u.userId), [
      'u1',
      'u2',
      'u3',
      'u4',
      'u5',
    ]);
  });

  test(
    'a loadMore page of an older search does not mix into the new list',
    () async {
      await controller.load();
      final gate = Completer<void>();
      service.searchGate = gate;
      final pending = controller.loadMore();
      expect(controller.loadingMore, isTrue);

      controller.setQuery('ann');
      await controller.load();
      expect(controller.users.map((u) => u.userId), ['u1', 'u4']);

      gate.complete();
      await pending;

      expect(controller.users.map((u) => u.userId), ['u1', 'u4']);
      expect(controller.hasMore, isFalse);
      expect(controller.loadingMore, isFalse);
    },
  );

  test('a failed loadMore keeps the list and reports the error', () async {
    await controller.load();
    service.searchError = const Network();

    await controller.loadMore();

    expect(controller.users, hasLength(3));
    expect(controller.state, ViewState.ready);
    expect(controller.loadMoreError, isA<Network>());
    expect(controller.hasMore, isTrue);
  });

  test('setQuery searches once after the debounce', () async {
    await controller.load();

    controller.setQuery('a');
    controller.setQuery('an');
    controller.setQuery('ann');
    expect(service.recorder.countOf('searchUsers'), 1);

    await _afterDebounce();

    expect(service.recorder.countOf('searchUsers'), 2);
    expect(service.recorder.calls.last.args, ['ann', 3, 0]);
    expect(controller.users.map((u) => u.userId), ['u1', 'u4']);
  });

  test('setQuery trims the text sent to the service', () async {
    controller.setQuery('  ann ');
    await _afterDebounce();

    expect(service.recorder.calls.last.args, ['ann', 3, 0]);
  });

  test('a failed search is an error state with retry through load', () async {
    service.searchError = const Network();

    await controller.load();

    expect(controller.state, ViewState.error);
    expect(controller.error, isA<Network>());

    service.searchError = null;
    await controller.load();
    expect(controller.state, ViewState.ready);
  });

  test('a new search clears the selection', () async {
    await controller.load();
    controller.select(controller.users.first);

    await controller.load();

    expect(controller.selected, isNull);
  });

  group('setRole', () {
    setUp(() async {
      await controller.load();
      controller.select(controller.users.first);
    });

    test('grants a role and shows it in the row and the selection', () async {
      final result = await controller.setRole(AccountRole.referee, on: true);

      expect(result, isOk<RoleChange>(RoleChange.granted));
      expect(controller.selected!.roles, {
        AccountRole.organizer,
        AccountRole.referee,
      });
      expect(controller.users.first.roles, controller.selected!.roles);
      expect(service.recorder.calls.last.method, 'setUserRole');
      expect(service.recorder.calls.last.args, [
        'u1',
        AccountRole.referee,
        true,
      ]);
    });

    test('revokes a role', () async {
      final result = await controller.setRole(AccountRole.organizer, on: false);

      expect(result, isOk<RoleChange>(RoleChange.revoked));
      expect(controller.selected!.roles, isEmpty);
      expect(controller.users.first.roles, isEmpty);
    });

    test('a refusal keeps the roles and returns the error', () async {
      service.roleError = const Conflict(ConflictKind.roleNotAssignable);

      final result = await controller.setRole(AccountRole.referee, on: true);

      expect(result, isA<Err<RoleChange>>());
      expect(
        (result as Err<RoleChange>).error,
        isConflict(ConflictKind.roleNotAssignable),
      );
      expect(controller.selected!.roles, {AccountRole.organizer});
      expect(controller.users.first.roles, {AccountRole.organizer});
      expect(controller.isBusy(AccountRole.referee), isFalse);
    });

    test('is busy for the role while the call is in flight', () async {
      final pending = controller.setRole(AccountRole.referee, on: true);

      expect(controller.isBusy(AccountRole.referee), isTrue);
      expect(controller.isBusy(AccountRole.organizer), isFalse);
      final second = await controller.setRole(AccountRole.referee, on: false);
      expect(second, isA<Err<RoleChange>>());
      expect(service.recorder.countOf('setUserRole'), 1);

      await pending;
      expect(controller.isBusy(AccountRole.referee), isFalse);
    });

    test('without a selection nothing is called', () async {
      controller.select(null);

      final result = await controller.setRole(AccountRole.referee, on: true);

      expect((result as Err<RoleChange>).error, isA<NotFound>());
      expect(service.recorder.countOf('setUserRole'), 0);
    });
  });

  group('account actions (S144)', () {
    setUp(() async {
      await controller.load();
      controller.select(controller.users.first);
    });

    test('sendPasswordReset calls the service and changes no row', () async {
      final before = controller.selected;

      final result = await controller.sendPasswordReset();

      expect(result, isA<Ok<void>>());
      expect(service.recorder.calls.last.method, 'sendPasswordReset');
      expect(service.recorder.calls.last.args, ['u1']);
      expect(controller.selected!.email, before!.email);
      expect(controller.isActionBusy(AdminAction.sendReset), isFalse);
    });

    test('updateFullName trims the name and refreshes the row', () async {
      final result = await controller.updateFullName('  Annie Lee ');

      expect(result, isA<Ok<void>>());
      expect(service.recorder.calls.last.args, ['u1', 'Annie Lee']);
      expect(controller.selected!.fullName, 'Annie Lee');
      expect(controller.users.first.fullName, 'Annie Lee');
    });

    test('a refusal returns the error and changes nothing', () async {
      service.accountError = const Validation({'fullName': 'required'}, null);

      final named = await controller.updateFullName('x');

      expect((named as Err<void>).error, isA<Validation>());
      expect(controller.selected!.fullName, 'Ann Lee');
      expect(controller.isActionBusy(AdminAction.updateName), isFalse);
    });

    test(
      'each action has its own busy state and refuses a second call',
      () async {
        final gate = Completer<void>();
        service.accountGate = gate;

        final pending = controller.sendPasswordReset();

        expect(controller.isActionBusy(AdminAction.sendReset), isTrue);
        expect(controller.isActionBusy(AdminAction.updateName), isFalse);
        final second = await controller.sendPasswordReset();
        expect(second, isA<Err<void>>());
        expect(service.recorder.countOf('sendPasswordReset'), 1);

        gate.complete();
        await pending;
        expect(controller.isActionBusy(AdminAction.sendReset), isFalse);
      },
    );

    test('without a selection nothing is called', () async {
      controller.select(null);

      final result = await controller.updateFullName('Annie');

      expect((result as Err<void>).error, isA<NotFound>());
      expect(service.recorder.countOf('updateFullName'), 0);
    });
  });
}
