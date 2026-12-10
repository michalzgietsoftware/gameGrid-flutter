# S109 Statistician link UI: declare, invite and accept

**Status:** Draft | **Release:** v0.9.0 Referee integration | **ID:** S109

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

- [ ] "This is me" and "Invite" appear only on statistician entries and only for managers.
- [ ] The token is read from the fragment and never logged or put into a query string (S100 rule).
- [ ] Accept requires the declaration checkbox; leaving removes the link and the role at once (S108).
- [ ] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/staff_link_controller_test.dart`
- `test/controllers/accept_staff_link_controller_test.dart`
- `test/pages/teams/accept_staff_link_page_test.dart`

## Open questions

None beyond S108.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
