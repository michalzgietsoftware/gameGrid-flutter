# S123 Members tab (existing users, without invitations)

**Status:** Draft | **Release:** v0.8.0 RBAC & invitations | **ID:** S123

**Depends on:** `2026-12-06_1356-league-member-management-rpcs.md`, `2026-12-06_1345-league-members-flutter-service.md`, `2026-12-06_1040-league-detail-shell-and-tabs.md`

## TLDR

The owner of a league gets a Members tab: the list of members with their role, an "Add member" dialog (e-mail of a person who already has an account, role admin or viewer), change of role, removal. Admins see the list without e-mail addresses and have no controls. A non-owner member can leave the league. Invitations by e-mail for people without an account, the pending list and revoking stay in S61 (after S59, S60, S62). Shortened path chosen by the owner on 2026-12-14.

## Goal

Roles can be granted from the app, so that admin and viewer access can be used and tested before the e-mail invitations exist.

## Non-goals

- No invitation e-mail, no pending invitations, no revoke (S61).
- No ownership transfer, no `owner` role in the role picker.
- No change of what the roles may do elsewhere (S56, S58 rules).

## Legacy behaviour reference

- SCR-LEAGUE tab pattern. NEW feature.

## Behaviour

- League tab `Members` is built for the owner and for an admin; a viewer or a non-member sees no tab. The owner route loads with `getMine`; the role comes from the membership (S58 `myRole` or a members load), not from comparing `user_id`.
- Rows: name (fallback: a neutral label when the profile has none), role badge, and for the owner the e-mail under the name. The owner's own row has no actions. For the owner each other row has a role menu (admin, viewer) and a remove action with a confirmation dialog.
- "Add member" (owner only): dialog with an e-mail field (format validation, trimmed) and a role choice (admin default, viewer). Errors from the service map to messages: unknown address, already a member, rate limited, no permission. After a successful add the list reloads.
- "Leave league" (non-owner member, shown where such a member can see the league; today the owner league route is owner-only, so the action is placed in the profile or dashboard league card when `myRole` is not owner: keep it minimal, hidden when not reachable, record the placement in the Backtrack).
- No hidden-button security: the RPCs of S122 decide; the UI only mirrors the rules through `LeagueRules` role methods.
- Layout: no overflow at 320 dp and text scale 2; 48 dp targets; semantics labels; light and dark.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/controllers/members_controller.dart` | create | load, add, change role, remove, leave; busy and error state |
| `lib/pages/league/members_tab.dart`, `lib/pages/league/add_member_dialog.dart` | create | view and dialog |
| `lib/pages/league/league_detail_page.dart` | change | the tab, built by role |
| `lib/components/**` | change if a shared widget is needed (role badge) | |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below, then `flutter gen-l10n` |
| folder `CLAUDE.md` files, `docs/rbac.md` | change | docs rule |

## Service API and Controller API

Uses `LeagueMemberService` from S122. `MembersController` takes the service, the league id and the caller's role; it exposes `members`, `loading`, `error`, `add(email, role)`, `changeRole(userId, role)`, `remove(userId)`, `leave()`.

## l10n keys

| Key | EN | PL |
|---|---|---|
| `membersTab` | Members | Członkowie |
| `membersAdd` | Add member | Dodaj członka |
| `membersAddEmail` | E-mail of an existing account | E-mail istniejącego konta |
| `membersAddRole` | Role | Rola |
| `membersRemove` | Remove | Usuń |
| `membersRemoveConfirm` | Remove this person from the league? | Usunąć tę osobę z ligi? |
| `membersLeave` | Leave league | Opuść ligę |
| `membersEmpty` | Only you so far. | Na razie tylko Ty. |
| `memberUserNotFound` | No account with this address. | Nie ma konta z tym adresem. |
| `memberAlreadyMember` | This person is already a member. | Ta osoba już jest członkiem. |
| `memberRateLimited` | Too many attempts. Try again later. | Zbyt wiele prób. Spróbuj później. |
| `roleOwner` | Owner | Właściciel |
| `roleAdmin` | Admin | Administrator |
| `roleViewer` | Viewer | Obserwator |

## Acceptance criteria

- [ ] The tab is in the tree for the owner and the admin only; the add, role and remove controls only for the owner.
- [ ] The owner row has no actions; the role picker never offers `owner`.
- [ ] Every service error shows a translated message; no raw error text.
- [ ] An admin sees no e-mail addresses.
- [ ] Both ARB files in sync; no overflow at 320 dp and scale 2; semantics test passes.
- [ ] With a local stack: the owner adds a second demo user as viewer, that user sees the league on the dashboard (S58 `listMine`) and cannot mutate.

## Tests to write

- `test/controllers/members_controller_test.dart` (role matrix and flows), `test/pages/league/members_tab_test.dart`, `test/pages/league/add_member_dialog_test.dart`; an e2e or integration check only if cheap.

## Open questions

None.

## Done when

The standard checklist; the owner adds a person by e-mail in the local app and checks both roles.
