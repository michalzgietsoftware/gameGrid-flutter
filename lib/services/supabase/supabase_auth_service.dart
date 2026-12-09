import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/app_error.dart';
import '../../domain/result.dart';
import '../../models/app_user.dart';
import '../../models/auth_models.dart';
import '../auth_service.dart';
import '../error_mapper.dart';
import '../supabase_provider.dart';

/// [AuthService] on top of `supabase.auth` (GoTrueClient).
///
/// The client is read on every call, never in the constructor, so building the service does not
/// touch `Supabase.instance` (the app may run with an invalid config).
class SupabaseAuthService implements AuthService {
  SupabaseAuthService({
    required this.provider,
    required this.siteUrl,
    this.isWeb = kIsWeb,
  });

  /// Mobile deep link of the auth callback (S15). Its scheme must match the Android intent filter
  /// and the iOS URL types; the list of redirect URLs is in `docs/auth-redirect-urls.md`.
  static const String mobileCallbackUrl = 'io.gamegrid.app://auth-callback';

  final SupabaseProvider provider;
  final String siteUrl;

  /// True on web: emails link to `<siteUrl>/auth/callback`. False on mobile: they link to
  /// [mobileCallbackUrl]. Injected so tests run both targets on the Dart VM.
  final bool isWeb;

  GoTrueClient get _auth => provider.client.auth;

  /// The site URL without trailing slashes, so the paths below join with exactly one `/`.
  String get _baseUrl => siteUrl.replaceFirst(RegExp(r'/+$'), '');

  /// Target of the callback URL, used by both the sign-up confirmation (S13) and the reset email.
  /// No query: Supabase matches the allow-list exactly, so `?type=recovery` would be rejected. The
  /// recovery signal comes from the session (`SessionController.recoveryPending`).
  String get _callbackUrl =>
      isWeb ? '$_baseUrl/auth/callback' : mobileCallbackUrl;

  @override
  AppUser? get currentUser {
    try {
      final user = _auth.currentUser;
      return user == null ? null : _toAppUser(user);
    } catch (_) {
      // Supabase is not initialised (invalid config): there is no session.
      return null;
    }
  }

  @override
  Stream<AuthEvent> get events {
    try {
      return _auth.onAuthStateChange.expand((state) {
        final event = _toAuthEvent(state);
        return event == null ? const <AuthEvent>[] : [event];
      });
    } catch (_) {
      return const Stream<AuthEvent>.empty();
    }
  }

  @override
  Future<Result<AppUser>> signIn(String email, String password) async {
    try {
      final response = await _auth.signInWithPassword(
        email: email,
        password: password,
      );
      final user = response.user;
      if (user == null) {
        return Err(Unknown(StateError('signInWithPassword returned no user')));
      }
      return Ok(_toAppUser(user));
    } on AuthRetryableFetchException catch (e, st) {
      return _fail(e, st);
    } on AuthException {
      // Generic on purpose: wrong password and unconfirmed email look the same to the user.
      return const Err(Validation({}, null));
    } catch (e, st) {
      return _fail(e, st);
    }
  }

  @override
  Future<Result<RegistrationOutcome>> signUp(
    String email,
    String password,
  ) async {
    try {
      final response = await _auth.signUp(
        email: email,
        password: password,
        emailRedirectTo: _callbackUrl,
      );
      // With email confirmation on, Supabase answers an existing email with a fake success whose
      // user has an EMPTY identities list (no error). Unverified against the live project (S10).
      final identities = response.user?.identities;
      if (identities != null && identities.isEmpty) {
        return const Err(Conflict(ConflictKind.emailAlreadyRegistered));
      }
      return Ok(
        response.session != null
            ? RegistrationOutcome.signedIn
            : RegistrationOutcome.needsEmailVerification,
      );
    } on AuthRetryableFetchException catch (e, st) {
      return _fail(e, st);
    } on AuthException catch (e, st) {
      if (_isAlreadyRegistered(e)) {
        return const Err(Conflict(ConflictKind.emailAlreadyRegistered));
      }
      return _fail(e, st);
    } catch (e, st) {
      return _fail(e, st);
    }
  }

  /// Supabase reports a taken email as `user_already_exists` (code) or with the message
  /// "User already registered" (older servers). Matched case-insensitively.
  static bool _isAlreadyRegistered(AuthException e) =>
      e.code == 'user_already_exists' ||
      e.message.toLowerCase().contains('already registered');

  @override
  Future<Result<void>> signOut() async {
    try {
      await _auth.signOut();
      return const Ok<void>(null);
    } catch (e, st) {
      return _fail(e, st);
    }
  }

  @override
  Future<Result<void>> requestPasswordReset(String email) async {
    try {
      await _auth.resetPasswordForEmail(email, redirectTo: _callbackUrl);
      return const Ok<void>(null);
    } on AuthRetryableFetchException catch (e, st) {
      return _fail(e, st);
    } on AuthException {
      // Anti-enumeration: an unknown email gets the same success as a known one.
      return const Ok<void>(null);
    } catch (e, st) {
      return _fail(e, st);
    }
  }

  @override
  Future<Result<void>> setNewPassword(String newPassword) async {
    try {
      await _auth.updateUser(UserAttributes(password: newPassword));
      return const Ok<void>(null);
    } catch (e, st) {
      // The update password form handles an expired link itself (linkExpired), so it must not end
      // the session (S52).
      return _fail(e, st, endsSession: false);
    }
  }

  @override
  Future<Result<void>> changePassword(
    String oldPassword,
    String newPassword,
  ) async {
    final user = currentUser;
    if (user == null) return const Err(Unauthenticated());
    try {
      try {
        await _auth.signInWithPassword(
          email: user.email,
          password: oldPassword,
        );
      } on AuthRetryableFetchException catch (e, st) {
        return _fail(e, st, endsSession: false);
      } on AuthException {
        return const Err(Validation({'oldPassword': 'invalid'}, null));
      }
      await _auth.updateUser(UserAttributes(password: newPassword));
      // The password is already changed: a failed sign-out must not turn this into an Err.
      try {
        await _auth.signOut();
      } catch (_) {}
      return const Ok<void>(null);
    } catch (e, st) {
      return _fail(e, st, endsSession: false);
    }
  }

  /// Maps a failure through [mapError] and reports it to the provider (S52). [endsSession] false
  /// keeps an Unauthenticated answer from ending the session (see [setNewPassword]).
  Result<T> _fail<T>(Object e, StackTrace st, {bool endsSession = true}) =>
      Err<T>(provider.report(mapError(e, st), endsSession: endsSession));

  /// Maps a Supabase auth event to the app's [AuthEvent]. Returns null for events the app ignores.
  /// The initial session becomes signedIn or signedOut depending on whether a session is stored.
  AuthEvent? _toAuthEvent(AuthState state) {
    switch (state.event) {
      case AuthChangeEvent.initialSession:
        return state.session != null ? AuthEvent.signedIn : AuthEvent.signedOut;
      case AuthChangeEvent.signedIn:
        return AuthEvent.signedIn;
      case AuthChangeEvent.signedOut:
        return AuthEvent.signedOut;
      case AuthChangeEvent.passwordRecovery:
        return AuthEvent.passwordRecovery;
      case AuthChangeEvent.tokenRefreshed:
        return AuthEvent.tokenRefreshed;
      default:
        return null;
    }
  }

  AppUser _toAppUser(User user) => AppUser(
    id: user.id,
    email: user.email ?? '',
    emailConfirmedAt: user.emailConfirmedAt == null
        ? null
        : DateTime.tryParse(user.emailConfirmedAt!),
  );
}
