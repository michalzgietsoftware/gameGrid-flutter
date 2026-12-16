# S123 Members tab (existing users, without invitations)

**Status:** Done | **Release:** v0.8.0 RBAC & invitations | **ID:** S123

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

## Backtrack

1. **Role source.** `getMine` filters `user_id = me`, so the league page only ever loads the owner's league, and `League.myRole` is null from it (no embed). The page takes the role as `league.myRole ?? owner` instead of a members load. An admin cannot open the page yet, so the admin branch is wired but not reachable today. Revisit with S61 or when `getMine` is widened. (S133: `getMine` is widened to members, so an admin now reaches the page and the Members tab; see the S133 Backtrack.)
2. **Tab count.** The league page's `TabController` is rebuilt when the count changes (4 with Members, 3 without). `?tab=members` for a tab the league does not show falls back to Teams.
3. **Leave league.** `MembersController.leave()` and the `membersLeave` key exist, but no button is placed. A non-owner member cannot reach the league page (item 1) and `ListMine` carries no role, so the dashboard card cannot show it. Placement waits for a reachable member route. (S133 made the league page reachable for members; the Leave placement itself is still open.)
4. **Extra l10n keys.** `membersUnnamed` (name fallback) and `membersRowActions` (menu tooltip) were added beyond the spec's table.
5. **`ownerRowLocked` text.** Kept on the generic `errorConflict`; no key was named by the spec for it. `userNotFound`, `alreadyMember` and `rateLimited` use the spec's `member*` keys.
6. **Role menu.** Row menu items are the two grantable roles and Remove (the spec names no menu labels); the current role is disabled.
7. **Controller API.** `MembersController` takes the caller role in its constructor (as the spec says) and exposes `callerRole`, `isAdding`, `isBusy(userId)` and `refreshError` in addition to the spec's members, loading, error, add, changeRole, remove and leave.
8. **Test files.** The dialog cases (default admin, viewer, invalid and empty address, unknown address, already a member, rate limited, pending lock, Cancel) are in `test/pages/league/add_member_dialog_test.dart`, as the spec lists. `members_tab_test.dart` keeps the view cases, the semantics check and the 320 dp / text scale 2 check (EN and PL, light and dark).
9. **Row semantics.** The row's `Semantics` node uses `explicitChildNodes: true`. Without it the children's text (name, e-mail) merged into the row label, so the label was not "Name, Role". The menu button keeps its own node and tooltip.
10. **Overflow sweep.** The two league tab cases seed the members fixture (owner with long name and e-mail, admin, viewer) through the new `leagueMembers` parameter of `testAppDependencies`, so the Members tab rows are laid out at 320 dp and scale 2. The sweep only checks for the `Add member` text; the row checks are in `members_tab_test.dart`.
11. **File size.** `lib/pages/league/league_detail_page.dart` is 438 lines, over the 400 soft limit and under the CI warning (500). `_tabsFor` and `_membersFor` read and replace page state (`_tabs`, `_shownTab`, `_members`), so moving them into a helper is not a cheap change. Left as is; revisit with the S61 tab work.
