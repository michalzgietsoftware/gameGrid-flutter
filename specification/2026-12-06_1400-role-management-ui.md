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

## Browser access to the invite function (CORS), required

The web app calls the Edge Function `invite-member` (S60) from the browser, so the function must answer CORS. S60 deliberately has no CORS headers (it had no UI). Owner decision 2026-12-15: this is a hard requirement of this spec, not an optional extra.

- `supabase/functions/invite-member/` answers the preflight `OPTIONS` request (204) and adds `Access-Control-Allow-Origin`, `-Headers` (`authorization, apikey, content-type, x-client-info`) and `-Methods: POST, OPTIONS` to EVERY response, including the 4xx and 5xx ones (a browser hides an error response without them).
- The allowed origin is not `*`: it comes from the function env (`SITE_URL`, plus the local dev origins in `config.toml` `[edge_runtime.secrets]`), so a foreign site cannot call the function with a user's token from a page it controls. Document the env value in `docs/smtp-setup.md` and in the production cutover runbook (owner step: set the secret on the hosted project).
- Deno tests: preflight, headers on 200/400/401/403/409/429/500, a foreign origin gets no allow-origin header.
- The Flutter `InvitationService` uses the Supabase client `functions.invoke` (so the apikey and the user JWT headers are sent) and maps the status codes 400/401/403/409/429 to `ConflictKind` / `AppError` values; a web e2e or manual check on the local stack (S128 script, extended or run by hand with `-d chrome`) must show the invitation going through from the browser, not only from curl.

## Acceptance criteria

- [ ] CORS as described above is in place and tested; an invitation sent from the web app in Chrome against the local stack works.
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
