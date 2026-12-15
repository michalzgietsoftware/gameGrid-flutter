# S62 Invitation acceptance flow

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S62

**Depends on:** `2026-12-06_1355-invite-edge-function-and-smtp.md`, `2026-12-06_1350-invitations-schema.md`, `2026-12-06_0950-route-guard-and-redirects.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. Route `/invitations/:token`: sign in or register (preserving the token via the guard's redirect), call `accept_league_invitation`, then open the league. Handles expired/revoked/mismatch states.

## Goal

Close the invite loop for new and existing users.

## Non-goals

- No bulk invites.

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-LOGIN / SCR-REGISTER redirect behaviour (S11, S12).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/invitations/accept_invitation_page.dart` | create | view |
| `lib/controllers/accept_invitation_controller.dart` | create | accept + states |
| `lib/router/routes.dart` | change | `invitation` |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

None new (reuse existing keys; no hardcoded strings).

## Acceptance criteria

- [x] Signed-out visitor is sent to login/register and returns to the invitation afterwards.
- [x] Success navigates to `/leagues/:id`; failure shows reason (expired, revoked, wrong account).
- [x] Token is not kept in browser history after acceptance.

## Tests to write

- `test/controllers/accept_invitation_controller_test.dart`: states

## Open questions

None.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Implementation (branch `feat/s62-invitation-accept-flow`). Dart and l10n only; no database change, and the RPC of S59 is used as it is.

- Service API and Controller API were "none" in this spec. The accept call needs a service (Supabase is reached only through `lib/services/`): `InvitationAcceptService` (`lib/services/invitation_accept_service.dart`), its Supabase implementation `lib/services/supabase/supabase_invitation_accept_service.dart`, the fake `test/fakes/fake_invitation_accept_service.dart`, and `AppDependencies.invitations`. The controller is `lib/controllers/accept_invitation_controller.dart` (outcome states, the token held only until a decided result).
- Model `lib/models/invitation_acceptance.dart`. Five `ConflictKind` values (`invitationInvalid`, `invitationRevoked`, `invitationAlreadyAccepted`, `invitationExpired`, `invitationEmailMismatch`) map the RPC `{error: key}` values; `mapInvitationRpcError` maps the 42501 `not_authenticated` raise (`lib/services/error_mapper.dart`).
- l10n: the spec said "none new". Ten keys were added in both ARB files (`invitation*`, `registerInvitationHint`), because no existing key says these outcomes.
- Routes: `Routes.invitation` (`/invitations/:token`, the S60 link) and `Routes.invitations` (`/invitations`, no token). After a decided refusal the page replaces the link with `/invitations` and hands the outcome over with the navigation (`extra`), so the token leaves the address bar. A reload of `/invitations` shows the generic invalid text. After success the page replaces the link with `/leagues/<id>`. A network failure stays on the link with Retry.
- Guard (`lib/router/auth_guard.dart`): `/invitations` and `/invitations/*` are protected (a signed-out visitor goes to `/login?redirect=...`). A signed-in visitor of `/`, `/login` or `/register` goes to the carried `redirect` when it is an in-app path that is not an auth page (S11 rules otherwise unchanged).
- Sign-in and sign-up (S12, S13): the login page replaces its entry after sign-in (`context.replace`), so the login entry with the token does not stay in history. The login-to-register and register-to-login links carry `redirect` (`Routes.withRedirect`). `RegisterPage` takes the `redirect` query.
- Sign-up with e-mail verification: the verification mail links to `/auth/callback` with no query (S15 allow-list), so the token does not survive the mail. It does not need to: the invitation e-mail itself still holds the link and the invitation stays pending for its seven days. The check-inbox state says so (`registerInvitationHint`, shown only when the carried redirect is an invitation). An account that signs in at once (no verification) is sent to the invitation by the guard.
- Mismatch: the result text tells the visitor to sign out and sign in with the invited address. There is no sign-out button on the result screen (the user menu does it).
- Not run: no database work and no integration test (shared local stack), so the RPC and the RLS path were not run against a stack. The service is tested against the loopback stub (request path and body, every refusal key, the not_authenticated raise). The browser flow from e-mail to league page was not run.
- Not covered by a widget test: the login and register redirect propagation (the `Routes.withRedirect` calls and the replace). It is covered by the guard table and `routes_test.dart`.

