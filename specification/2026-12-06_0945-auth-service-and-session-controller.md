# S10 AuthService and SessionController

**Status:** Draft | **Release:** v0.2.0 Auth & Profile | **ID:** S10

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

- [ ] `signIn` maps every auth failure to `Validation` with a generic 'invalid email or password' kind (old behaviour: no distinction between wrong password and unconfirmed email).
- [ ] `resetPassword` returns `Ok` even when the email is unknown (anti-enumeration) except for network errors.
- [ ] `changePassword(old,new)` = re-authenticate with `signInWithPassword` using the current email, then `updateUser`, then `signOut` (old behaviour). Wrong old password -> `Validation({'oldPassword': ...})`.
- [ ] `SessionController.status` is `unknown` until the first auth event/`currentSession` read, then `signedIn` or `signedOut`; passwordRecovery event sets `recoveryPending=true`.
- [ ] Redirect URLs come from `AppConfig.siteUrl` (S03).

## Tests to write

- `test/controllers/session_controller_test.dart`: unknown -> signedIn -> signedOut, recovery event
- `test/services/supabase_auth_service_test.dart`: error mapping using a mocked `GoTrueClient` (mocktail)

## Open questions

- Registration with an already registered email: Supabase may return an obfuscated success (no error) when email confirmation is on. Old code relied on the 'already registered' message (409). Verify against the live project and decide the UX (S13).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
