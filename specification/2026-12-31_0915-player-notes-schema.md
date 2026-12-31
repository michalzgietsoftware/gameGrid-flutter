# S175 Player notes: schema, visibility, availability and RPCs

**Status:** Draft | **Release:** v0.11.0 Team management | **ID:** S175

**Depends on:** `2026-12-31_0900-team-management-design-record.md`, `2026-12-31_0905-team-member-links.md`, `2026-12-31_0910-team-plan-flag-and-seats.md`

## TLDR

Backend. Managers and staff write dated notes about a person of their team in four categories; a player reads the own published notes of the categories the team shows to that player (S172 sections 3 and 4). This spec adds the notes table, the team default and the override per player, the availability status without a reason (measure M3), the export for an access request, the count of notes a player has not seen, and the deletion of notes 3 months after a plan ended. All access goes through RPCs.

## Goal

Notes and their visibility rule enforced in the database, so a hidden note or a draft never reaches a player.

## Non-goals

- No UI (S176, S178). No notification e-mail.
- No attachments, no comments or replies (S172 T3), no history of edits.
- No health data field of any kind (S172 T4).

## Legacy behaviour reference

NEW.

## Design notes

**Types.** `team_note_category` (`remark`, `to_train`, `strength`, `weakness`), `team_note_status` (`draft`, `published`), `team_note_visibility` (`staff_only`, `player`), `team_person_availability` (`available`, `unavailable`).

**Tables** (RLS on, no policy: RPC only).

- `team_person_notes(id, team_profile_id, person_id references team_people on delete cascade, category, body text check 1 to 2000 characters after trim, status, author_id references auth.users on delete set null, created_at, updated_at, published_at)`. `published_at` is set when the status first becomes `published`.
- `team_note_settings(team_profile_id primary key, remark, to_train, strength, weakness team_note_visibility not null default 'staff_only', updated_at)`. A missing row means all `staff_only`.
- `team_person_note_overrides(person_id primary key references team_people on delete cascade, remark, to_train, strength, weakness team_note_visibility null)`. Null means "use the team default".
- `team_people` gains `availability team_person_availability not null default 'available'`, `unavailable_until date null` (only with `unavailable`) and `notes_seen_at timestamptz null`. There is no reason column (M3).

**Who.** `can_write_team_notes(p_team_profile_id)`: access level `manager` or `staff` (S173). Every RPC below except the last two calls `require_team_feature(team, 'notes')` (S174).

| RPC | Caller | Effect |
|---|---|---|
| `list_person_notes(p_person_id uuid)` | writer | all notes of the person, drafts included, with `author_name` and `is_mine` |
| `team_notes_overview(p_team_profile_id uuid)` | writer | for each person: counts by category, availability |
| `create_person_note(p_person_id, p_category, p_body, p_status)` | writer | new note; `notes_limit_reached` at `max_notes_per_person` (`app_config`, 300) |
| `update_person_note(p_note_id, p_category, p_body, p_status)`, `delete_person_note(p_note_id)` | the author, or a manager | edit overwrites, delete is hard |
| `get_team_note_settings(p_team_profile_id)` | writer | defaults and all overrides |
| `set_team_note_settings(p_team_profile_id, p_settings jsonb)`, `set_person_note_overrides(p_person_id, p_overrides jsonb)` | manager | T6: the team decides |
| `set_person_availability(p_person_id, p_availability, p_until date)` | writer | M3 |
| `my_player_card(p_team_profile_id uuid)` | a linked person of the team | own notes that are `published` and whose effective category value is `player`: `category`, `body`, `published_at`; plus own availability. No author (T18). |
| `my_unseen_notes()` | any signed-in user | for each team: number of notes visible to the caller with `published_at` later than `notes_seen_at` |
| `mark_my_notes_seen(p_team_profile_id uuid)` | a linked person | sets `notes_seen_at` |
| `export_person_notes(p_person_id uuid)` | manager | every note of the person, hidden and draft included, as JSON (S172 section 8.3). Works without a plan. |
| `delete_team_notes(p_team_profile_id uuid)` | team owner | deletes all notes of the team. Works without a plan. |

- Effective visibility of a category for a person: the override when not null, otherwise the team default.
- A person linked as staff also has a card (`my_player_card`) with the notes about that person, by the same rule.
- Errors: `not_authenticated`, `not_team_member`, `not_note_writer`, `not_team_manager`, `not_allowed` (42501); `person_not_found`, `note_not_found` (P0002); `invalid_note`, `invalid_argument` (22023); `notes_limit_reached`, `plan_required` (P0001).

**Purge (T26).** `purge_lapsed_team_data()`, security definer, run daily by cron: for each team with `team_plan_ended_at` more than 3 months ago, deletes its notes, overrides and settings. S180 extends the function for reports.

**Personal data.** Notes, visibility values and availability are in S172 section 8.1. No audit table.

## Files to create / change

Paths use the layout of today. If the regrouping of the app code by context (S172 T30) has landed, the files go to the matching context folder.

| Path | Action | Purpose |
|---|---|---|
| `supabase/migrations/<ts>_team_person_notes.sql` | create | types, tables, columns, functions, RPCs, cron job |
| `supabase/tests/team_person_notes.test.sql` | create | pgTAP |
| `supabase/CLAUDE.md`, `agent_docs/supabase-rls-rbac.md`, `agent_docs/error-codes.md` | change | file map, rules, identifiers |

## Service API

None in this spec (S176).

## Controller API

None in this spec.

## l10n keys

None (no UI).

## Acceptance criteria

- [ ] A manager and a linked coach create, list, edit and delete notes; a coach cannot edit or delete another writer's note, a manager can.
- [ ] A player gets from `my_player_card` only the own notes that are published and visible by the effective setting; a draft, a `staff_only` category and a note about another person are never returned (tested for each).
- [ ] The override of a player beats the team default in both directions; a change takes effect in the next call.
- [ ] A new team shows nothing to players.
- [ ] Anon and a stranger get an error from every RPC; no table is readable or writable by API roles directly.
- [ ] With the flag on and no plan, the read and write RPCs raise `plan_required`; `export_person_notes` and `delete_team_notes` still work.
- [ ] `purge_lapsed_team_data` deletes the notes of a team whose plan ended more than 3 months ago and keeps the others.
- [ ] S172 measure M3: `team_people` has an availability status and an optional date and no reason column.

## Tests to write

- `supabase/tests/team_person_notes.test.sql`

## Open questions

None. Decided in S172 (T6, T7, T13, T14, T18, T26).

## Done when

- [ ] Acceptance criteria above all checked
- [ ] `supabase db reset`, `supabase db lint`, `supabase test db` green
- [ ] No new user-facing strings
- [ ] `supabase/CLAUDE.md` and the agent docs updated
- [ ] Roadmap row status updated in `specification/roadmap.md`
- [ ] One PR for this spec only
