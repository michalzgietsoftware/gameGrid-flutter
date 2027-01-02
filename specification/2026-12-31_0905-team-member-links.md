# S173 Team member links: accounts for players and coaching staff

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S173

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-09_1410-statistician-role-schema.md`, `2026-12-09_1315-team-roster-schema.md`

## TLDR

Backend. The account link of S108 works only for a staff entry with the role `statistician`. This spec opens it to players and to the coaching staff (`head_coach`, `assistant_coach`), so a roster entry of an adult can carry an account (S172 T5, section 2). It adds the access level of a user in a team (`manager`, `staff`, `player`) and an RPC that gives a linked member the roster projection of the own team. The link RPCs keep their names and signatures. A minor entry cannot be linked. Nothing is paid here; the seat check comes with S174.

## Goal

One link mechanism for every person of a team who gets an account, and one function that answers "what is this user in this team".

## Non-goals

- No notes (S175), no seats or plan (S174), no UI (S177).
- No access for the other staff roles (`physiotherapist`, `doctor`, `team_manager`, `board_member`, `president`; S172 T13).
- No change to `is_statistician`, `is_match_statistician` or the statistics access rules.

## Legacy behaviour reference

NEW. Extends S108 (`supabase/migrations/20261222170000_statistician_role.sql`, `20261222180000_peek_staff_link.sql`).

## Design notes

**Linkable roles.** `player`, `head_coach`, `assistant_coach`, `statistician`.

- The constraint `team_people_user_link_statistician` is replaced by `team_people_user_link_role`: `user_id is null` or the entry has at least one linkable role.
- `team_people_clear_link` clears the link when the entry has no linkable role left (today: when `statistician` is removed), and also when `is_minor` becomes true.
- A minor entry is refused by every link RPC with `minor_cannot_be_linked`. The test for "minor" is `team_person_is_minor` (S185 turns it into the checkbox only).
- The declaration version stored on the row (`user_declaration_version`, S108) is the record that the person confirmed being an adult: the text shown at accept says so (S177). No new column.

**Access level.** `team_access_level(p_team_profile_id uuid) returns text`, stable, security definer, empty search path, for `auth.uid()`:

| Value | Rule |
|---|---|
| `manager` | a row in `team_managers` |
| `staff` | a linked entry with `head_coach`, `assistant_coach` or `statistician` |
| `player` | a linked entry with `player` and none of the staff roles above |
| null | anything else, also when the team has no manager |

A manager who is also linked to an entry is `manager`.

**RPCs.**

| RPC | Change |
|---|---|
| `link_staff_self`, `create_staff_link`, `claim_staff_link` | accept any linkable entry of an adult. `not_a_statistician_entry` is replaced by `not_a_linkable_entry`; new `minor_cannot_be_linked` (P0001). |
| `peek_staff_link(p_token)` | also returns `kind` (`staff` or `player`) and the roles of the entry, so the accept page shows the right statement. Additive. |
| `my_staff_links()` | also returns `access_level` and the roles of the entry. Additive. |
| `unlink_staff` | unchanged. |
| `get_team_roster_for_member(p_team_profile_id uuid)` (new) | caller has an access level in the team; returns for each entry `person_id`, `first_name`, `last_name`, `alias`, `jersey_number`, `position`, `roles`, `is_me`. Never birth year, gender, height, minor flag, consent fields or `user_id`. Raises `not_team_member` (42501). |

- `team_people` stays readable only by managers (RLS unchanged). Members read through the RPC.
- The app maps `not_a_statistician_entry` today; until S177 ships, the new identifier falls to the unknown error in a case the current UI cannot reach.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_team_member_links.sql` | create | constraint, trigger, `team_access_level`, RPC changes, `get_team_roster_for_member` |
| `supabase/tests/team_member_links.test.sql` | create | pgTAP |
| `supabase/tests/statistician_role.test.sql`, `supabase/tests/peek_staff_link.test.sql` | change | new identifier, additive fields |
| `supabase/CLAUDE.md`, `agent_docs/supabase-rls-rbac.md`, `agent_docs/error-codes.md` | change | file map, access levels, new identifiers |

## Service API

None in this spec (S177).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] A player entry and a coach entry of an adult can be linked by "this is me" and by a staff link; an entry with only other staff roles cannot (`not_a_linkable_entry`).
- [ ] A minor entry cannot be linked; marking a linked entry as a minor clears the link.
- [ ] Removing the last linkable role clears the link; a linked statistician keeps the statistician role as before (the S108 tests stay green).
- [ ] `team_access_level` returns `manager`, `staff`, `player` or null by the table above, for anon, a stranger, a player, a coach and a manager.
- [ ] `get_team_roster_for_member` returns only the projection fields and refuses a stranger and anon.
- [ ] S172 measures: none applies (no free text, no policy text, no roster field added).

## Tests to write

- `supabase/tests/team_member_links.test.sql`

## Open questions

None. Decided in S172 (T5, T13).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` and the agent docs updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
