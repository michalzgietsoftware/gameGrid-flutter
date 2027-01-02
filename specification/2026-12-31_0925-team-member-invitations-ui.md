# S177 Team member invitations: invite a player or coach, accept as an adult

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S177

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-31_0905-team-member-links.md`, `2026-12-09_1415-statistician-link-ui.md`, `2026-12-31_0920-player-notes-ui.md`

## TLDR

UI for S173. The "This is me" and "Invite" actions of the statistician entry (S109) now appear on every linkable entry of an adult: players, head coach, assistant coach, statistician. The accept page shows a statement that fits the entry and includes "I am at least 18 years old". A manager can remove an account link from the person form. The profile section "My statistician roles" becomes "My teams" and lists every team the user is linked to. With the plan flag on, the manager sees the seats in use.

## Goal

A manager gives a player or a coach access to the team with one link, and the person accepts it as an adult.

## Non-goals

- No player view (S178). No e-mail invitation: the link is copied or shown as a QR code, as in S109.
- No automatic link at registration.

## Legacy behaviour reference

NEW. Extends S109 (`lib/pages/teams/staff_link_dialog.dart`, `accept_staff_link_page.dart`).

## Design notes

- `StaffLinkActions` is shown for an entry with a linkable role and no account. For an entry marked as a minor it is replaced by the hint `memberLinkMinorHint`.
- The invitation dialog names what the person will get: a player sees the own card, a coach or statistician can write notes.
- Accept page: `peek_staff_link` returns `kind`. The statement is `memberLinkDeclarationPlayer` or `memberLinkDeclarationStaff`; a statistician entry keeps the S109 text followed by the adult sentence. New version constants in `lib/domain/consent_texts.dart`; the accepted version is sent to the RPC.
- Person form of a linked entry: "Remove account link" with a confirmation (calls `unlink_staff`).
- Seats: when `team_plan_state.required` is true the roster header shows `memberSeatsUsed`. `seats_exhausted` and `plan_required` have their own messages.
- Profile: the section lists team, access level (manager entries are not listed here) and "Leave".
- The token rules of S109 stay: fragment only, never logged, kept in `StaffLinkTokenStore` across sign-in.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `lib/services/team_roster_service.dart`, `lib/services/supabase/supabase_team_roster_service.dart`, `test/fakes/fake_team_roster_service.dart` | change | `kind` and roles from `peekStaffLink`, access level in `myStaffLinks` |
| `lib/models/staff_link.dart`, `lib/models/team_person.dart` | change | `kind`, access level, linkable roles |
| `lib/domain/roster_rules.dart`, `lib/domain/consent_texts.dart` | change | `isLinkable`, declaration versions |
| `lib/controllers/staff_link_controller.dart`, `lib/controllers/accept_staff_link_controller.dart`, `lib/controllers/statistician_roles_controller.dart` | change | all linkable entries, unlink, memberships |
| `lib/pages/teams/staff_link_dialog.dart`, `lib/pages/teams/accept_staff_link_page.dart`, `lib/pages/teams/person_form_dialog.dart`, `lib/pages/teams/roster_person_tile.dart`, `lib/pages/teams/team_editor_page.dart`, `lib/pages/profile/statistician_roles_section.dart` | change | views |
| `lib/domain/app_error.dart`, `agent_docs/error-codes.md` | change | `notALinkableEntry`, `minorCannotBeLinked`, `seatsExhausted` |
| `lib/l10n/app_en.arb`, `lib/l10n/app_pl.arb` | change | keys below |

## Service API

```dart
Future<Result<StaffLinkPreview>> peekStaffLink(String token); // team name, kind, roles
Future<Result<List<StaffLink>>> myStaffLinks();               // now with accessLevel
```

## Controller API

```dart
class AcceptStaffLinkController extends ChangeNotifier {
  StaffLinkPreview? get preview;
  Future<Result<String>> accept({required bool declarationAccepted});
}
```

## l10n keys

| Key | EN | PL |
|---|---|---|
| `memberLinkInvitePlayer` | Invite the player to the team | Zaproś zawodnika do drużyny |
| `memberLinkInviteStaff` | Invite to the staff | Zaproś do sztabu |
| `memberLinkDeclarationPlayer` | I am a player of {team} and I am at least 18 years old. | Jestem zawodnikiem drużyny {team} i mam ukończone 18 lat. |
| `memberLinkDeclarationStaff` | I am a member of the staff of {team} and I am at least 18 years old. | Należę do sztabu drużyny {team} i mam ukończone 18 lat. |
| `memberLinkAdultSentence` | I am at least 18 years old. | Mam ukończone 18 lat. |
| `memberLinkAcceptedPlayer` | You now have access to {team}. | Masz teraz dostęp do drużyny {team}. |
| `memberLinkMinorHint` | A person marked as a minor cannot have an account. | Osoba oznaczona jako niepełnoletnia nie może mieć konta. |
| `memberLinkRemove` | Remove account link | Odłącz konto |
| `memberLinkRemoveConfirm` | This person will lose access to the team. The entry and its notes stay. | Ta osoba straci dostęp do drużyny. Wpis i notatki zostaną. |
| `memberSeatsUsed` | Accounts in use: {used} of {seats} | Wykorzystane dostępy: {used} z {seats} |
| `appErrorSeatsExhausted` | All accesses of the plan are in use. | Wszystkie dostępy z planu są wykorzystane. |
| `appErrorMinorCannotBeLinked` | A minor cannot be linked to an account. | Osoby niepełnoletniej nie można połączyć z kontem. |
| `profileMyTeams` | My teams | Moje drużyny |
| `profileMyTeamsEmpty` | You are not linked to any team. | Nie masz połączenia z żadną drużyną. |

## Acceptance criteria

- [ ] The link actions appear on player, coach and statistician entries of adults and only for managers; a minor entry shows the hint.
- [ ] The accept page shows the statement for the entry kind and requires the checkbox; the accepted version is sent.
- [ ] A manager removes an account link after a confirmation.
- [ ] The seats line appears only when the plan is required; `seats_exhausted` shows its message.
- [ ] The profile section lists every linked team with its access level and "Leave".
- [ ] The token never appears in a query string or a log (S109 tests stay green).
- [ ] S172 measures: none applies (no free text about a person).
- [ ] Both languages; no overflow at 320 dp and text scale 2.

## Tests to write

- `test/controllers/staff_link_controller_test.dart` (extended)
- `test/controllers/accept_staff_link_controller_test.dart` (extended)
- `test/pages/teams/accept_staff_link_page_test.dart` (extended)
- `test/pages/teams/staff_link_dialog_test.dart` (extended)
- `test/pages/profile/statistician_roles_section_test.dart` (extended)
- `test/domain/roster_rules_test.dart`

## Open questions

1. S182 (policies) must be merged before this spec reaches production. It is not a code dependency.

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `flutter analyze` clean and `flutter test` green
- [ ] New strings present in both ARB files, `flutter gen-l10n` run, no hardcoded user-facing strings
- [ ] Relevant `CLAUDE.md` maps updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
