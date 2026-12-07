# S10 AuthService and SessionController

**Status:** Done | **Release:** v0.2.0 Auth & Profile | **ID:** S10

**Depends on:** `2026-12-06_0910a-system-users-bootstrap-and-dev-seed.md`, `2026-12-06_0920-service-fake-pattern-and-test-harness.md`, `2026-12-06_0910-supabase-bootstrap-and-app-config.md`

## TLDR

Wrap `supabase.auth` in an `AuthService` interface and add a `SessionController` (`ChangeNotifier`) that exposes the current user and listens to `onAuthStateChange`. Native supabase_flutter session persistence replaces the cookie/middleware/Bearer machinery; `externalLogin`, `X-API-Key` and rate limiting are not ported.

## Goal

A single source of truth for 'who is logged in' that the router guard (S11) and every screen can read.

## Non-goals

- No screens.
- No profile row access (S16).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- API-AUTH-LOGIN, API-AUTH-REGISTER, API-AUTH-RESET, API-AUTH-UPDATE, API-AUTH-LOGOUT, SCR-AUTH-CALLBACK, API-AUTH-EXTERNAL (explicitly not ported).
- Q-10 (do not pre-validate password length on login), Q-16.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/app_user.dart` | create | `AppUser {id, email, emailConfirmedAt}` |
| `lib/services/auth_service.dart` | create | abstract interface |
| `lib/services/supabase/supabase_auth_service.dart` | create | implementation on `GoTrueClient` |
| `lib/controllers/session_controller.dart` | create | listens to `Stream<AuthChange>` |
| `test/fakes/fake_auth_service.dart` | create | controllable stream + canned results |
| `lib/app_dependencies.dart` | change | register `AuthService`, `SessionController` |

## Service API

```dart
abstract class AuthService {
  AppUser? get currentUser;
  Stream<AuthEvent> get events; // signedIn, signedOut, passwordRecovery, tokenRefreshed
  Future<Result<AppUser>> signIn(String email, String password);
  Future<Result<RegistrationOutcome>> signUp(String email, String password); // needsEmailVerification
  Future<Result<void>> signOut();
  Future<Result<void>> requestPasswordReset(String email);
  Future<Result<void>> setNewPassword(String newPassword);               // recovery flow: no re-auth, no sign-out
  Future<Result<void>> changePassword(String oldPassword, String newPassword); // re-auth, update, sign out
}
```

## Controller API

```dart
class SessionController extends ChangeNotifier {
  SessionStatus get status;       // unknown | signedIn | signedOut
  AppUser? get user;
  bool get recoveryPending;
  Future<void> signOut();
}
```

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] `signIn` maps every auth failure to `Validation` with a generic 'invalid email or password' kind (old behaviour: no distinction between wrong password and unconfirmed email).
- [x] `resetPassword` returns `Ok` even when the email is unknown (anti-enumeration) except for network errors.
- [x] `changePassword(old,new)` = re-authenticate with `signInWithPassword` using the current email, then `updateUser`, then `signOut` (old behaviour). Wrong old password -> `Validation({'oldPassword': ...})`.
- [x] `SessionController.status` is `unknown` until the first auth event/`currentSession` read, then `signedIn` or `signedOut`; passwordRecovery event sets `recoveryPending=true`.
- [x] Redirect URLs come from `AppConfig.siteUrl` (S03).

## Tests to write

- `test/controllers/session_controller_test.dart`: unknown -> signedIn -> signedOut, recovery event
- `test/services/supabase_auth_service_test.dart`: error mapping using a mocked `GoTrueClient` (mocktail)

## Open questions

- Registration with an already registered email: Supabase may return an obfuscated success (no error) when email confirmation is on. Old code relied on the 'already registered' message (409). Verify against the live project and decide the UX (S13).

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [x] One commit for this spec only (branch dev, no PRs)

## Backtrack

Implementation deviations (S10 implementation, same change as the code):

- `AuthEvent` and `RegistrationOutcome` live in `lib/models/auth_models.dart` (the spec left the location open). `AppUser` is in `lib/models/app_user.dart` without a Flutter or Supabase import; the mapping from the Supabase user is in `supabase/supabase_auth_service.dart`.
- The controller is `lib/controllers/session_controller.dart` and listens to `AuthService.events` (the spec said `Stream<AuthChange>`, which is not an app type).
- Added `SessionController.start()` (subscribes, and sets `signedIn` at once when a stored user exists). `bootstrapApp` calls it only when Supabase is configured.
- Added `SessionController.clearRecoveryPending()`, needed by S15.
- The initial session event is mapped to `signedIn` or `signedOut` (`initialSession` is not in the spec's event list). Other Supabase events (`userUpdated`, `mfaChallengeVerified`, `userDeleted`) are ignored.
- Redirect URLs: a private `_redirectTo` getter in `SupabaseAuthService` returns `siteUrl` for both `emailRedirectTo` and `redirectTo`. S15 changes the callback path there.
- `mapError` does not classify `AuthRetryableFetchException` (it becomes `Unknown`). `SupabaseAuthService` maps it to `Network` itself. Moving that case into `error_mapper.dart` would be cleaner; not done here to keep the change inside the listed files.
- `signIn`: every `AuthException` becomes `Validation({}, null)`, except fetch failures, which become `Network` (a 5xx also counts as a fetch failure).
- `requestPasswordReset`: every `AuthException` (including rate limits) returns `Ok`; fetch failures return `Err(Network)`.
- `changePassword`: no current user gives `Unauthenticated`; a wrong old password gives `Validation({'oldPassword': 'invalid'}, null)`.
- `currentUser` and `events` are not `Result` getters. They return null or an empty stream when the client cannot be read, so they never throw.
- `SessionController.signOut()` returns `Future<void>` as specified, so a failed `Err` from the service is dropped. A sign-out failure is therefore not shown. Revisit if S16 needs it.
- `setNewPassword` with no session gets `AuthSessionMissingException` (status 400), which `mapError` turns into `Validation`. The legacy "link expired" (401) message is not reproduced; S15 has to handle it.
- Test wiring beyond the listed files: `test/helpers/test_dependencies.dart` gained `fakeDependencies(...)`, and about 9 widget and helper tests switched from `AppDependencies(` to it. `test/app_bootstrap_test.dart` mocks the Supabase client so `start()` runs without the network.
- No `lib/models/CLAUDE.md` was created: the root CLAUDE.md does not list a micro map for `lib/models/`.
- `signIn` returns `Err(Unknown)` when Supabase returns no user (no session data to map).
- With an invalid config `session.start()` is never called, so the status stays `unknown` permanently; `ConfigErrorPage` is shown instead, so no screen depends on it.
- `changePassword`: a `signOut` failure after a successful `updateUser` is ignored and the method returns `Ok` (the password did change).

Open question (unchanged, still open): registration with an already-registered email may return an obfuscated success (no error) when confirmation is on. Not verified against a live project. The `signUp` tests cover only the two response shapes given by the mocked client.
