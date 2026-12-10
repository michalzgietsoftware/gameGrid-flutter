# S62 Invitation acceptance flow

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S62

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

- [ ] Signed-out visitor is sent to login/register and returns to the invitation afterwards.
- [ ] Success navigates to `/leagues/:id`; failure shows reason (expired, revoked, wrong account).
- [ ] Token is not kept in browser history after acceptance.

## Tests to write

- `test/controllers/accept_invitation_controller_test.dart`: states

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
