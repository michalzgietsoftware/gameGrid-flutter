import 'dart:async';

import 'package:game_grid/domain/client_origin.dart';
import 'package:game_grid/domain/result.dart';
import 'package:game_grid/models/app_user.dart';
import 'package:game_grid/models/auth_models.dart';
import 'package:game_grid/services/auth_service.dart';

import 'fake_supabase_helpers.dart';

/// Controllable [AuthService] for tests. [emit] pushes auth events; the canned results are returned
/// by each method (defaults are successes). Every call is recorded in [recorder].
class FakeAuthService implements AuthService {
  final CallRecorder recorder = CallRecorder();

  /// The client origin passed to the last [signUp] and [requestPasswordReset] (S134); null when the
  /// call had none.
  ClientOrigin? lastSignUpClient;
  ClientOrigin? lastResetClient;

  final StreamController<AuthEvent> _events =
      StreamController<AuthEvent>.broadcast();

  @override
  AppUser? currentUser;

  Result<AppUser> signInResult = ok(
    const AppUser(id: 'user-1', email: 'player@example.com'),
  );
  Result<RegistrationOutcome> signUpResult = ok(
    RegistrationOutcome.needsEmailVerification,
  );
  Result<void> signOutResult = okVoid();
  Result<void> requestPasswordResetResult = okVoid();
  Result<void> setNewPasswordResult = okVoid();
  Result<void> changePasswordResult = okVoid();
  Result<void> deleteAccountResult = okVoid();

  @override
  Stream<AuthEvent> get events => _events.stream;

  /// Pushes [event] to every listener.
  void emit(AuthEvent event) => _events.add(event);

  /// True while the controller under test is subscribed to [events].
  bool get hasListener => _events.hasListener;

  /// Closes the event stream; call from tearDown when a test used it.
  Future<void> close() => _events.close();

  @override
  Future<Result<AppUser>> signIn(String email, String password) async {
    recorder.record('signIn', [email, password]);
    return signInResult;
  }

  @override
  Future<Result<RegistrationOutcome>> signUp(
    String email,
    String password, {
    ClientOrigin? client,
  }) async {
    recorder.record('signUp', [email, password]);
    lastSignUpClient = client;
    return signUpResult;
  }

  @override
  Future<Result<void>> signOut() async {
    recorder.record('signOut');
    return signOutResult;
  }

  @override
  Future<Result<void>> requestPasswordReset(
    String email, {
    ClientOrigin? client,
  }) async {
    recorder.record('requestPasswordReset', [email]);
    lastResetClient = client;
    return requestPasswordResetResult;
  }

  @override
  Future<Result<void>> setNewPassword(String newPassword) async {
    recorder.record('setNewPassword', [newPassword]);
    return setNewPasswordResult;
  }

  @override
  Future<Result<void>> changePassword(
    String oldPassword,
    String newPassword,
  ) async {
    recorder.record('changePassword', [oldPassword, newPassword]);
    return changePasswordResult;
  }

  @override
  Future<Result<void>> deleteAccount(String password) async {
    recorder.record('deleteAccount', [password]);
    return deleteAccountResult;
  }
}
