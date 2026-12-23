# S109 Statistician link UI: declare, invite and accept

**Status:** Done | **Release:** v0.9.0 Referee integration | **ID:** S109

**Depends on:** `2026-12-09_1410-statistician-role-schema.md`, `2026-12-09_1335-my-teams-and-team-editor-ui.md`

## TLDR

Owner requirement C (2026-12-09). In the team editor (S97), a staff entry with the `statistician` role gets "This is me" (manager links their own account, with the declaration checkbox) or "Invite to the statistician role" (single-use link `<SITE_URL>/staff/claim#t=<token>` with copy, share and QR). The invited person opens the link, signs in or registers, reads the declaration "I am the statistician of {team}" and accepts. The profile page lists the user's statistician links with "Leave". Linked entries show a small account icon in the editor.

## Goal

Managers can grant, and statisticians can accept or leave, the statistician role without operator help.

## Non-goals

- No automatic claim on signup (unlike S100): the statistician signs in, then accepts. Keeps the signup trigger single-purpose.

## Legacy behaviour reference

NEW. UI pattern: S100.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/services/team_roster_service.dart` (+ implementation, fake) | change | `linkSelf`, `createStaffLink`, `claimStaffLink`, `unlinkStaff`, `myStaffLinks` |
| `lib/controllers/staff_link_controller.dart`, `lib/controllers/accept_staff_link_controller.dart` | create | manager side, invitee side |
| `lib/pages/teams/staff_link_dialog.dart`, `lib/pages/teams/accept_staff_link_page.dart` | create | views |
| `lib/pages/teams/person_form_dialog.dart`, `lib/pages/profile/` (profile page) | change | entry points, "My statistician roles" list |
| `lib/router/routes.dart`, `lib/router/app_router.dart` | change | `/staff/claim` |
| `lib/domain/consent_texts.dart` | change | `StatisticianDeclaration.version` |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
Future<Result<void>> linkSelf(String personId);
Future<Result<ClaimLink>> createStaffLink(String personId);
Future<Result<String>> claimStaffLink(String token); // team name
Future<Result<void>> unlinkStaff(String personId);
Future<Result<List<StaffLink>>> myStaffLinks();
```

## Controller API

```dart
class AcceptStaffLinkController extends BaseController {
  AcceptStaffLinkController(String token, TeamRosterService roster);
  Future<Result<String>> accept({required bool declarationAccepted});
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `staffLinkThisIsMe` | This is me | To ja |
| `staffLinkInvite` | Invite to the statistician role | Zaproś do roli statystyka |
| `staffLinkDeclaration` | I am the statistician of {team} and will record statistics for its matches. | Jestem statystykiem drużyny {team} i będę prowadzić statystyki jej meczów. |
| `staffLinkAccepted` | You are now the statistician of {team}. | Jesteś teraz statystykiem drużyny {team}. |
| `staffLinkLeave` | Leave this role | Zrezygnuj z tej roli |
| `profileStatisticianRoles` | My statistician roles | Moje role statystyka |

## Acceptance criteria

- [x] "This is me" and "Invite" appear only on statistician entries and only for managers.
- [x] The token is read from the fragment and never logged or put into a query string (S100 rule).
- [x] Accept requires the declaration checkbox; leaving removes the link and the role at once (S108).
- [x] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/staff_link_controller_test.dart`
- `test/controllers/accept_staff_link_controller_test.dart`
- `test/pages/teams/accept_staff_link_page_test.dart`

## Open questions

None beyond S108.

## Done when

- [x] Acceptance criteria above all checked
- [x] `flutter analyze` clean and `flutter test` green
- [x] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [x] Relevant `CLAUDE.md` maps updated
- [x] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only

## Backtrack

Recorded during the S109 implementation (iteration 1). None of these changes SQL or `netlify.toml`.

1. **Base class.** There is no `BaseController`. `StaffLinkController` and `AcceptStaffLinkController` are `ChangeNotifier`s with their own busy and error state, because their actions return a `ClaimLink`, a link or a team name, not a `Result<void>` that `LoadableController.run` accepts. `StatisticianRolesController` (profile list) mixes in `LoadableController` as the S64 and S107 controllers do.
2. **Service signatures.** `linkSelf(personId, declarationVersion)` and `claimStaffLink(token, declarationVersion)` take the declaration version as a parameter: the RPCs require `declaration_version` (S108), and the spec's signatures did not carry it. `createStaffLink` returns the model `ClaimLink` (new `lib/models/staff_link.dart`, with `toString` that hides the token). `myStaffLinks` returns `StaffLink` rows (same file). `unlinkStaff` is the spec's `unlinkStaff`.
3. **Extra controllers and a store.** Not in the spec: `StatisticianRolesController` (`lib/controllers/statistician_roles_controller.dart`) for the profile list, and `StaffLinkTokenStore` (`lib/controllers/staff_link_token_store.dart`) for the token between the link page and the sign-in redirect (point 4).
4. **Token survival across sign-in.** The auth guard builds `?redirect=` from the path and query only, so the fragment would be lost, and a query parameter would put the token in the URL (forbidden). Chosen solution: `/staff/claim` is always open in `authRedirect` (like `/matches/*`); the route builder passes `state.uri.fragment` to `AcceptStaffLinkPage`, which stores the token in a `StaffLinkTokenStore` created once inside `createRouter`, then replaces the location with the bare `/staff/claim` (only when a `GoRouter` is present). Signed out, the page offers sign-in and registration with `?redirect=/staff/claim` and no token; after sign-in the page reads the token back from the store. The store is memory only: a reload or a new tab loses it, and the invitee opens the link again. Registration with e-mail confirmation may open the link in another tab (the existing invitation flow has the same limit). The store is cleared after an accept or an invalid token; a network failure keeps it for Retry.
5. **Declaration text (iteration 2 replaces the iteration 1 text).** The invitee sees the same statement as the manager, `staffLinkDeclaration` with the team name ("I am the statistician of {team} ..."). The team name is read by `peek_staff_link` (migration `20261222180000_peek_staff_link.sql`), called once after sign-in: it is read-only, claims and links nothing, does not spend the token, shares the claim's rate-limit bucket (five failed attempts in ten minutes), and is executable by authenticated only. The accept call then sends the declaration. One version, `StatisticianDeclaration.version` (`statistician-declaration-2027-01`), covers both pages. The iteration 1 text (`staffLinkDeclarationUnnamed`, no team name) is removed. The invitee sees the team name before ticking the box, so the statement is the one the spec defines.
6. **Extra l10n keys** (both ARB files): `staffLinkInviteHint`, `staffLinkDeclarationRequired`, `staffLinkAcceptButton`, `staffLinkTitle`, `staffLinkSignInPrompt`, `staffLinkSignIn`, `staffLinkRegister`, `staffLinkInvalid`, `staffLinkRateLimited`, `staffLinkLeft`, `staffLinkPaused`, `staffLinkLinkedBadge`, `staffLinkLeaveConfirm` (confirm text before leaving), `profileStatisticianRolesEmpty`, `appErrorStaffNotStatistician`, `appErrorStaffAlreadyLinked`, `appErrorStaffNotLinked`. The spec's six keys are used as written.
7. **Error kinds.** Three new `ConflictKind` values: `notAStatisticianEntry`, `staffAlreadyLinked`, `staffNotLinked` (S108 deferred their mapping to this spec). `claimInvalid` and `claimRateLimited` (existing, from S86) now have their own texts in `appErrorMessage`, because the accept page shows them. `declaration_version_required` stays `Unknown` (client bug). The table is in `agent_docs/error-codes.md`.
8. **Share.** The spec asked for copy, share and QR. Implemented: copy (`CopyLinkButton`) and QR (`showQrDialog` with its download and print). There is no native share sheet: the app has no share plugin, and adding one is a new dependency, not part of this spec.
9. **Account icon.** `TeamPerson.isAccountLinked` (bool) is read from `user_id` in the roster select (the table has a select grant for `authenticated`). The account id itself is not kept in the model. The icon is on `RosterPersonTile`.
10. **Entry points.** "This is me" and "Invite" are not on the roster tile: they are in the edit form of a statistician entry (`StaffLinkActions`, `lib/pages/teams/staff_link_dialog.dart`, embedded by `person_form_dialog.dart`). They show only for a statistician entry with no account, and the invite only when `SITE_URL` is set. The editor owns a `StaffLinkController` and reloads the roster after the form (`TeamEditorController.refreshRoster`, new). A manager cannot unlink an entry from the editor (the spec lists Leave only in the profile); not added.
11. **Profile section.** "My statistician roles" is a profile section (`statistician_roles_section.dart`), shown only when the team roster service is wired. Leave asks for confirmation first (`staffLinkLeaveConfirm`).
12. **Routing.** `Routes.staffClaim` (`/staff/claim`) and its guard row. `netlify.toml` needed no change: the existing `/*` SPA fallback serves it.
13. **Tests.** The three spec test files exist, plus: `test/services/supabase/supabase_staff_link_service_test.dart`, `test/services/staff_link_error_mapper_test.dart`, `test/domain/staff_link_url_test.dart`, `test/controllers/statistician_roles_controller_test.dart`, `test/pages/teams/staff_link_dialog_test.dart`, `test/pages/profile/statistician_roles_section_test.dart`, and `test/helpers/app_error_matchers.dart` (`isConflict`, `isOk`: `Conflict` and `Ok` have no value equality). Widget tests cover 320 dp and text scale 2 in EN and PL for the accept page, the staff link actions and the dialogs, and the profile list.
14. **Iteration 2 (verifier fixes).** (a) Team named in the declaration: `peek_staff_link` RPC, migration, pgTAP `supabase/tests/peek_staff_link.test.sql` (18 checks: valid, expired, claimed, revoked, wrong token, rate limit shared with claim, claim still works after a peek, grants, no session). (b) `peekStaffLink` on the service, Supabase implementation, fake, with service and controller tests. (c) `AcceptStaffLinkController.peek()` after sign-in; the page shows `staffLinkDeclaration(team)`, the preview's invalid and rate-limit texts on refusal. (d) New key `staffLinkOpenAgain` (both ARB files): signed in with no token (reload, e-mail confirmation or sign-in return that lost the fragment) shows "Open the invitation link again", not `staffLinkInvalid`; the token store is memory only, so this is the expected path after those events. (e) `staffLinkDeclarationUnnamed` removed from both ARB files; `flutter gen-l10n` run. (f) Docs: supabase/CLAUDE.md, lib/services, lib/controllers, lib/pages, agent_docs/error-codes.md.
