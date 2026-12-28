# S136 Staff list includes players with a staff role

**Status:** Draft | **Release:** v0.9.1 Team editor polish and account roles | **ID:** S136

**Depends on:** `2026-12-09_1335-my-teams-and-team-editor-ui.md`, `2026-12-09_1415-statistician-link-ui.md`

## TLDR

The team editor (S97) splits the roster into Players and Staff by one rule: a person with the `player` role is a player, everyone else is staff. A person who plays and is also, for example, the team's statistician therefore shows up only under Players, and the manager does not find them under Staff. From now on such a person shows in both lists: under Players as before, under Staff with their staff roles only. It is the same roster entry, so editing or deleting it from either list acts on that one entry. Owner request 2026-12-28.

## Goal

The Staff list shows every person who holds a staff role, whether or not they also play.

## Non-goals

- No schema, RLS or RPC change: `team_people.roles` already holds several roles per person (S93).
- No change of the Players list, the person form, the role rules (captain needs player, S97 rule 16) or the statistician link flow (S108, S109).
- No role-by-role removal from the list: deleting still deletes the whole entry; a single role is removed in the edit form.
- The public team page (S102, v0.10.0) is not touched; it decides its own grouping.

## Legacy behaviour reference

NEW (owner request 2026-12-28). Changes the S97 rule `staff = no player role`.

## Behaviour

- **Staff roles** are every `TeamRole` except `player` and `captain` (captain is a player attribute and needs the player role).
- `TeamEditorController.players`: unchanged, the people with the `player` role.
- `TeamEditorController.staff`: the people with at least one staff role, in the service order. A person with `player` and a staff role is in both lists; a person with only `player` (and maybe `captain`) is only in Players; a person with only staff roles is only in Staff, as before.
- **Staff tile:** in the Staff list the tile of a person shows the name, the nickname, the account-linked badge (S109) and the staff roles only. Number, position, player and captain are not shown there. The Players tile is unchanged (it still lists the person's staff roles after number and position).
- **Edit and delete:** tapping the person in either list opens the same edit form for the same entry (for a statistician entry with the S109 statistician actions). Delete in either list asks the existing confirmation (`personDeleteConfirm`, "Delete this person and all their data?") and deletes the entry, so it leaves both lists.
- **Counts:** each section title keeps its own count (`Staff (n)`); a person in both lists counts in both. The roster limit and any other count of people are unchanged (they count entries, not list rows).

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/models/team_person.dart` | change | `TeamRole.isStaff` (every role except `player` and `captain`) |
| `lib/controllers/team_editor_controller.dart` | change | `staff`: people with at least one staff role |
| `lib/pages/teams/roster_person_tile.dart` | change | `staffView` flag: staff roles only, no number, position or captain |
| `lib/pages/teams/team_editor_page.dart` | change | `_RosterSection` passes `staffView: true` for the Staff list |
| `test/controllers/team_editor_controller_test.dart` | change | split rules for player-only, staff-only and player with a staff role |
| `test/pages/teams/team_editor_page_test.dart` | change | a player-statistician appears in both sections; the Staff tile shows no number or position |
| `test/models/team_person_test.dart` | change or create | `isStaff` for every role |

## Service API

None.

## Controller API

```dart
// lib/models/team_person.dart
enum TeamRole {
  ...;
  /// A staff role: every role except player and captain (captain is a player attribute).
  bool get isStaff => this != TeamRole.player && this != TeamRole.captain;
}

// lib/controllers/team_editor_controller.dart
/// Staff: the roster people with at least one staff role ([TeamRole.isStaff]), in the service order.
/// A player with a staff role is also in [players].
List<TeamPerson> get staff;
```

## l10n keys

None.

## Acceptance criteria

- [ ] A person with the roles `player` and `statistician` is in `players` and in `staff`; one with `player` and `captain` only is only in `players`; one with `head_coach` only is only in `staff` (controller test).
- [ ] `TeamRole.isStaff` is false for `player` and `captain` and true for every other value (model test over `TeamRole.values`).
- [ ] The team editor shows the player-statistician under Players and under Staff; the Staff tile shows the statistician role and no number or position; the Players tile is unchanged (widget test).
- [ ] Tapping the person in the Staff list opens the edit form of the same entry; deleting from the Staff list removes it from both lists (widget test with the fake roster service).
- [ ] No schema, service or ARB change (`git diff --stat` shows only the files above and the micro maps).

## Tests to write

- `test/controllers/team_editor_controller_test.dart` (extended)
- `test/pages/teams/team_editor_page_test.dart` (extended)
- `test/models/team_person_test.dart` (extended or new)

## Open questions

1. Delete in the Staff list deletes the whole entry, also when the person plays. Default: keep it, the confirmation already says "this person and all their data"; removing only the staff role is done in the edit form. If the owner wants a "remove from staff" action that only drops the staff roles, it is a follow-up spec.

## Done when

The standard checklist; on the test site a person with the roles player and statistician shows under Players and under Staff in My teams > team.
