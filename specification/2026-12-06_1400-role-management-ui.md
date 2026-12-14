# S61 Members tab and role management UI

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S61

**Depends on:** `2026-12-06_1358-members-tab-without-invitations.md`, `2026-12-06_1355-invite-edge-function-and-smtp.md`, `2026-12-06_1345-league-members-flutter-service.md`, `2026-12-06_1040-league-detail-shell-and-tabs.md`

## TLDR

NEXT PHASE (after parity). Backend change: this is the first release allowed to change the schema. Supersedes the polymorphic `resource_objects`/`user_roles` design in `docs/legacy/planning/v0.4.0-rbac-monetization-plan.md`; the owner chose `league_members`. New 'Members' tab (owner/admin only): list members and pending invitations, invite by email with role, change role, remove member, revoke invitation.

**Narrowed 2026-12-14:** the Members tab itself (list, add an existing user by e-mail, change role, remove, leave) is built by S123 on top of the S122 RPCs. This spec now adds only what needs invitations: invite by e-mail for a person without an account (role picker), the pending invitations list and revoking one, on top of the S123 tab. Where the text below says the tab, the list, change role or remove, S123 delivers it.

## Goal

UI for the roles feature.

## Non-goals

- No ownership transfer (Backlog).

## Legacy behaviour reference

See [`docs/legacy/behaviour-inventory.md`](../docs/legacy/behaviour-inventory.md) (search the ids below).

- SCR-LEAGUE tab pattern.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/pages/league/members_tab.dart` | create | view |
| `lib/controllers/members_controller.dart` | create | list + mutations |
| `lib/pages/league/invite_dialog.dart` | create | email + role form |
| `lib/services/invitation_service.dart` | create | `invite`, `listPending`, `revoke` calling the edge function / table |

## Service API

None in this spec.

## Controller API

None in this spec.

## l10n keys

Add to BOTH `lib/l10n/app_en.arb` and `lib/l10n/app_pl.arb`, then `flutter gen-l10n`.

| Key | EN | PL |
|---|---|---|
| `membersTab` | Members | Członkowie |
| `membersInvite` | Invite | Zaproś |
| `roleOwner` | Owner | Właściciel |
| `roleAdmin` | Admin | Administrator |
| `roleViewer` | Viewer | Obserwator |

## Acceptance criteria

- [ ] Tab hidden for viewer role; owner row cannot be removed or demoted.
- [ ] Invite validates email format and shows pending state after success.
- [ ] All strings in both ARB files.

## Tests to write

- `test/controllers/members_controller_test.dart`: role matrix and flows

## Open questions

None.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant micro maps (`lib/**/AGENTS.md`) and `CLAUDE.md` updated if files/ownership changed
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
