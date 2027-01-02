import 'package:flutter_test/flutter_test.dart';
import 'package:game_grid/controllers/account_roles_controller.dart';
import 'package:game_grid/controllers/session_controller.dart';
import 'package:game_grid/domain/app_error.dart';
import 'package:game_grid/models/account_role.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';

import '../fakes/fake_account_role_service.dart';
import '../fakes/fake_auth_service.dart';

const _user = AppUser(id: 'user-1', email: 'player@example.com');

/// Lets the broadcast stream and the unawaited read deliver their results.
Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeAuthService auth;
  late SessionController session;
  late FakeAccountRoleService service;
  late AccountRolesController roles;

  setUp(() {
    auth = FakeAuthService();
    session = SessionController(auth);
    service = FakeAccountRoleService(roles: {AccountRole.organizer});
    roles = AccountRolesController(service, session);
  });

  tearDown(() async {
    roles.dispose();
    session.dispose();
    await auth.close();
  });

  Future<void> signIn() async {
    auth.currentUser = _user;
    auth.emit(AuthEvent.signedIn);
    await _flush();
  }

  test('nothing is read and nothing is held while signed out', () async {
    session.start();
    await _flush();
    expect(roles.roles, isEmpty);
    expect(roles.loaded, isFalse);
    expect(roles.has(AccountRole.organizer), isFalse);
    expect(service.recorder.countOf('myRoles'), 0);
  });

  test('sign-in reads the roles of the signed-in user', () async {
    session.start();
    await signIn();
    expect(service.recorder.countOf('myRoles'), 1);
    expect(roles.loaded, isTrue);
    expect(roles.has(AccountRole.organizer), isTrue);
    expect(roles.has(AccountRole.teamOwner), isFalse);
  });

  test('a session already signed in at start reads the roles', () async {
    auth.currentUser = _user;
    session.start();
    await _flush();
    expect(roles.has(AccountRole.organizer), isTrue);
    expect(roles.loaded, isTrue);
  });

  test('a token refresh of the same user does not read again', () async {
    session.start();
    await signIn();
    auth.emit(AuthEvent.tokenRefreshed);
    await _flush();
    expect(service.recorder.countOf('myRoles'), 1);
  });

  test('a token refresh that changes the user object but not the id keeps the roles and does not read again', () async {
    session.start();
    await signIn();
    // The session notifies (the user object differs), the roles controller must not read again.
    auth.currentUser = AppUser(
      id: _user.id,
      email: _user.email,
      emailConfirmedAt: DateTime.utc(2027, 1, 1),
    );
    var notified = 0;
    roles.addListener(() => notified++);
    auth.emit(AuthEvent.tokenRefreshed);
    await _flush();
    expect(service.recorder.countOf('myRoles'), 1);
    expect(roles.loaded, isTrue);
    expect(roles.has(AccountRole.organizer), isTrue);
    expect(notified, 0);
  });

  test('sign-out clears the roles', () async {
    session.start();
    await signIn();
    auth.currentUser = null;
    auth.emit(AuthEvent.signedOut);
    await _flush();
    expect(roles.roles, isEmpty);
    expect(roles.loaded, isFalse);
    expect(roles.has(AccountRole.organizer), isFalse);
  });

  test('refresh reads again after the owner grants a role', () async {
    session.start();
    await signIn();
    service.roles = {AccountRole.organizer, AccountRole.teamOwner};

    await roles.refresh();

    expect(service.recorder.countOf('myRoles'), 2);
    expect(roles.has(AccountRole.teamOwner), isTrue);
  });

  test('refresh while signed out does not call the service', () async {
    session.start();
    await roles.refresh();
    expect(service.recorder.countOf('myRoles'), 0);
  });

  test('a failed read keeps the previous roles and loaded', () async {
    session.start();
    await signIn();
    service.error = const Network();

    await roles.refresh();

    expect(roles.has(AccountRole.organizer), isTrue);
    expect(roles.loaded, isTrue);
  });

  test('a failed first read keeps buttons hidden', () async {
    service.error = const Network();
    session.start();
    await signIn();
    expect(roles.loaded, isFalse);
    expect(roles.has(AccountRole.organizer), isFalse);
  });

  test('a read that finishes after sign-out is dropped', () async {
    session.start();
    await signIn();
    service.roles = {AccountRole.referee};
    final pending = roles.refresh();
    auth.currentUser = null;
    auth.emit(AuthEvent.signedOut);
    await _flush();
    await pending;
    expect(roles.roles, isEmpty);
    expect(roles.loaded, isFalse);
  });

  test('notifies listeners when the roles change', () async {
    session.start();
    var notified = 0;
    roles.addListener(() => notified++);
    await signIn();
    expect(notified, greaterThan(0));
  });

  test('a failed first read keeps the error and loaded false until a read succeeds', () async {
    service.error = const Network();
    session.start();
    await signIn();
    expect(roles.loaded, isFalse);
    expect(roles.error, isA<Network>());

    service.error = null;
    await roles.refresh();
    expect(roles.loaded, isTrue);
    expect(roles.error, isNull);
    expect(roles.has(AccountRole.organizer), isTrue);
  });

  test(
    'a failed refresh after a successful read keeps the roles and no error',
    () async {
      session.start();
      await signIn();
      service.error = const Network();
      await roles.refresh();
      expect(roles.loaded, isTrue);
      expect(roles.error, isNull);
      expect(roles.has(AccountRole.organizer), isTrue);
    },
  );

  test('sign-out clears the error', () async {
    service.error = const Network();
    session.start();
    await signIn();
    expect(roles.error, isNotNull);

    auth.emit(AuthEvent.signedOut);
    await _flush();
    expect(roles.error, isNull);
  });
}
